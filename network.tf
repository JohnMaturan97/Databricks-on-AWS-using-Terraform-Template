/**
 * Customer-managed VPC networking for Databricks on AWS.
 *
 * This creates:
 * - one VPC
 * - two public subnets for NAT gateways
 * - two private subnets for Databricks workspace compute
 * - internet gateway
 * - two NAT gateways
 * - route tables and associations
 * - one security group for Databricks workspace resources
 * - Databricks account-level network registration
 */

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  /**
   * Use the first two AZs in the target region.
   */
  databricks_azs = slice(data.aws_availability_zones.available.names, 0, 2)

  /**
   * CIDR layout carved from var.vpc_cidr.
   *
   * Example with default 10.20.0.0/16:
   * - public  subnet 1: 10.20.0.0/24
   * - public  subnet 2: 10.20.1.0/24
   * - private subnet 1: 10.20.10.0/24
   * - private subnet 2: 10.20.11.0/24
   */
  public_subnet_cidrs = [
    cidrsubnet(var.vpc_cidr, 8, 0),
    cidrsubnet(var.vpc_cidr, 8, 1)
  ]

  private_subnet_cidrs = [
    cidrsubnet(var.vpc_cidr, 8, 10),
    cidrsubnet(var.vpc_cidr, 8, 11)
  ]
}

/**
 * VPC for Databricks customer-managed networking.
 */
resource "aws_vpc" "databricks_vpc" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(
    local.tags,
    {
      Name     = "${local.name_prefix}-databricks-vpc"
      Workload = "databricks-network"
    }
  )
}

/**
 * Internet gateway for public subnet egress.
 */
resource "aws_internet_gateway" "databricks_igw" {
  vpc_id = aws_vpc.databricks_vpc.id

  tags = merge(
    local.tags,
    {
      Name     = "${local.name_prefix}-databricks-igw"
      Workload = "databricks-network"
    }
  )
}

/**
 * Public subnets used by NAT gateways.
 */
resource "aws_subnet" "public" {
  count = 2

  vpc_id                  = aws_vpc.databricks_vpc.id
  availability_zone       = local.databricks_azs[count.index]
  cidr_block              = local.public_subnet_cidrs[count.index]
  map_public_ip_on_launch = true

  tags = merge(
    local.tags,
    {
      Name     = "${local.name_prefix}-public-${count.index + 1}"
      Tier     = "public"
      Workload = "databricks-network"
    }
  )
}

/**
 * Private subnets used by Databricks workspace compute.
 */
resource "aws_subnet" "private" {
  count = 2

  vpc_id                  = aws_vpc.databricks_vpc.id
  availability_zone       = local.databricks_azs[count.index]
  cidr_block              = local.private_subnet_cidrs[count.index]
  map_public_ip_on_launch = false

  tags = merge(
    local.tags,
    {
      Name     = "${local.name_prefix}-private-${count.index + 1}"
      Tier     = "private"
      Workload = "databricks-network"
    }
  )
}

/**
 * Elastic IPs for NAT gateways.
 */
resource "aws_eip" "nat" {
  count = 2

  domain = "vpc"

  tags = merge(
    local.tags,
    {
      Name     = "${local.name_prefix}-nat-eip-${count.index + 1}"
      Workload = "databricks-network"
    }
  )
}

/**
 * NAT gateway per AZ for private subnet outbound internet access.
 */
resource "aws_nat_gateway" "nat" {
  count = 2

  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id

  depends_on = [aws_internet_gateway.databricks_igw]

  tags = merge(
    local.tags,
    {
      Name     = "${local.name_prefix}-nat-${count.index + 1}"
      Workload = "databricks-network"
    }
  )
}

/**
 * Public route table.
 */
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.databricks_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.databricks_igw.id
  }

  tags = merge(
    local.tags,
    {
      Name     = "${local.name_prefix}-public-rt"
      Workload = "databricks-network"
    }
  )
}

/**
 * Associate public subnets to public route table.
 */
resource "aws_route_table_association" "public" {
  count = 2

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

/**
 * Private route table per AZ.
 */
resource "aws_route_table" "private" {
  count = 2

  vpc_id = aws_vpc.databricks_vpc.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat[count.index].id
  }

  tags = merge(
    local.tags,
    {
      Name     = "${local.name_prefix}-private-rt-${count.index + 1}"
      Workload = "databricks-network"
    }
  )
}

/**
 * Associate private subnets to private route tables.
 */
resource "aws_route_table_association" "private" {
  count = 2

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

/**
 * Security group for Databricks-managed workspace resources in your VPC.
 *
 * This keeps intra-workspace traffic open within the same security group
 * and allows outbound traffic to the internet via NAT.
 */
resource "aws_security_group" "databricks_workspace" {
  name        = "${local.name_prefix}-databricks-workspace-sg"
  description = "Security group for Databricks workspace resources"
  vpc_id      = aws_vpc.databricks_vpc.id

  ingress {
    description = "Allow all traffic within the same security group"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(
    local.tags,
    {
      Name     = "${local.name_prefix}-databricks-workspace-sg"
      Workload = "databricks-network"
    }
  )
}

/**
 * Register the customer-managed network with Databricks account APIs.
 */
resource "databricks_mws_networks" "customer_managed_network" {
  provider           = databricks.accounts
  account_id         = var.databricks_account_id
  network_name       = "${local.name_prefix}-customer-managed-network"
  vpc_id             = aws_vpc.databricks_vpc.id
  subnet_ids         = aws_subnet.private[*].id
  security_group_ids = [aws_security_group.databricks_workspace.id]

  depends_on = [
    aws_route_table_association.private,
    aws_route_table_association.public
  ]
}
