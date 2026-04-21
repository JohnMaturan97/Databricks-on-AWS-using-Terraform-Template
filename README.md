# Databricks on AWS using Terraform

## Overview

This Terraform template provisions a Databricks workspace on AWS with customer-managed networking and supporting AWS infrastructure. It is designed as a starter template for deploying a Databricks workspace in your own AWS account using Terraform, with clear separation between AWS resources and Databricks account-level configuration.

![Databricks on AWS using Terraform Architecture Diagram](databricks_aws_tf_arch_diagram.png)

## What this template creates

This template provisions the following components:

- Databricks account-level resources
  - MWS credentials
  - MWS storage configuration
  - MWS network registration
  - MWS workspace
- AWS infrastructure
  - Customer-managed VPC
  - Public subnets for NAT gateways
  - Private subnets for Databricks workspace compute resources
  - Internet gateway
  - NAT gateways
  - Route tables and route table associations
  - Security group for Databricks workspace resources
  - Cross-account IAM role for Databricks
  - Workspace root S3 bucket
  - Raw landing S3 bucket
  - Optional Unity Catalog / external access IAM role

## Architecture

At a high level, the deployment works like this:

1. Terraform provisions AWS infrastructure in your AWS account.
2. Terraform registers Databricks account-level resources using the Databricks account console APIs.
3. The Databricks workspace is created and attached to the customer-managed VPC using the registered `network_id`.
4. Users access the Databricks workspace through the Databricks control plane.
5. Workspace storage and project data are stored in AWS S3.

## Repository structure

```text
.
├── provider.tf
├── variables.tf
├── dbx.tf
├── network.tf
├── uc_s3_role.tf
├── outputs.tf
└── README.md
```

## File descriptions

### `provider.tf`
Defines:
- Terraform version and required providers
- Terraform Cloud backend configuration
- AWS provider
- Databricks account-level provider alias

### `variables.tf`
Defines deployment inputs such as:
- AWS region
- Databricks account ID
- Databricks account console host
- Base tags
- Propagation wait durations
- VPC CIDR range

### `dbx.tf`
Creates the core Databricks and AWS resources:
- Cross-account IAM role for Databricks
- Workspace root S3 bucket
- Raw landing S3 bucket
- Databricks credentials object
- Databricks storage configuration
- Databricks workspace

### `network.tf`
Creates and registers the customer-managed network:
- VPC
- Public subnets
- Private subnets
- Internet gateway
- NAT gateways
- Route tables
- Security group
- Databricks MWS network object

### `uc_s3_role.tf`
Creates a dedicated IAM role intended for Unity Catalog or external storage access workflows.

### `outputs.tf`
Exports useful deployment values such as:
- Workspace URL
- Workspace ID
- S3 bucket names
- IAM role ARNs
- VPC and subnet IDs
- Databricks network ID

## Prerequisites

Before using this template, make sure you have:

- An AWS account with permissions to create VPC, subnet, route table, NAT, IAM, and S3 resources
- A Databricks account with account admin privileges
- Terraform 1.5 or later
- Databricks and AWS credentials configured securely
- A Terraform Cloud organization and workspace, if using the remote backend as defined in `provider.tf`

## Required configuration

Update the placeholder values in the Terraform files before deployment.

### In `provider.tf`
Replace:
- `<ORG_HERE>`
- `<WORKSPACE_NAME_HERE>`

### In `dbx.tf`
Replace:
- `<PROJECT_NAME_HERE>`
- `<ENV_HERE>`
- `<WORKSPACE_NAME_HERE>`

You should use lowercase, S3-safe naming values for project and environment strings.

## Terraform Cloud Workspace variables

If you are using Terraform Cloud, configure the following workspace variables.

### Environment variables

Set these as **Environment Variables** in the Terraform Cloud workspace:

- `AWS_ACCESS_KEY_ID`
- `AWS_SECRET_ACCESS_KEY`
- `DATABRICKS_ACCOUNT_ID`
- `DATABRICKS_CLIENT_ID`
- `DATABRICKS_CLIENT_SECRET`

These are used by the AWS and Databricks providers for authentication.

### Terraform variables

Set these as **Terraform Variables** in the Terraform Cloud workspace:

- `databricks_account_id`
- `databricks_account_console_host`

You can also set these optional Terraform variables if you want to override defaults:

- `aws_region`
- `vpc_cidr`
- `base_tags`
- `iam_propagation_wait`
- `s3_policy_propagation_wait`

### Example Terraform Cloud variable mapping

#### Environment Variables
```text
AWS_ACCESS_KEY_ID=xxxxxxxxxxxxxxxxxxxx
AWS_SECRET_ACCESS_KEY=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
DATABRICKS_ACCOUNT_ID=12345678-1234-1234-1234-123456789012
DATABRICKS_CLIENT_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
DATABRICKS_CLIENT_SECRET=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
```

#### Terraform Variables
```hcl
databricks_account_id           = "12345678-1234-1234-1234-123456789012"
databricks_account_console_host = "https://accounts.cloud.databricks.com"
aws_region                      = "us-east-1"
vpc_cidr                        = "10.20.0.0/16"

base_tags = {
  Owner           = "PlatformEngineering"
  CostCenter      = "DataPlatform"
  ManagedBy       = "Terraform"
  Platform        = "Databricks"
  Confidentiality = "Internal"
}
```

## Example variables

You can supply variables using Terraform Cloud workspace variables or a `terraform.tfvars` file.

Example:

```hcl
aws_region                      = "us-east-1"
databricks_account_id           = "12345678-1234-1234-1234-123456789012"
databricks_account_console_host = "https://accounts.cloud.databricks.com"
vpc_cidr                        = "10.20.0.0/16"

base_tags = {
  Owner           = "PlatformEngineering"
  CostCenter      = "DataPlatform"
  ManagedBy       = "Terraform"
  Platform        = "Databricks"
  Confidentiality = "Internal"
}
```

## Deployment steps

### 1. Initialize Terraform

```bash
terraform init
```

### 2. Review the execution plan

```bash
terraform plan
```

### 3. Apply the deployment

```bash
terraform apply
```

## Networking model

This template uses customer-managed networking.

That means the workspace is deployed with:
- A dedicated VPC created by Terraform
- Private subnets for Databricks workspace compute resources
- Public subnets for NAT gateways
- A Databricks network registration resource
- A workspace attached to that network using `network_id`

This template does not use the AWS default VPC.

## Security notes

- The workspace root bucket has versioning, encryption, and public access blocks enabled.
- The raw landing bucket has versioning, encryption, and public access blocks enabled.
- The Databricks cross-account role is created using the Databricks-generated assume-role and permission policies.
- The workspace security group allows self-referenced internal traffic and outbound traffic.
- NAT gateways are used for outbound internet access from private subnets.

## Outputs

After a successful apply, Terraform outputs useful values including:

- Databricks workspace URL
- Databricks workspace ID
- Workspace root bucket name
- Raw landing bucket name
- Databricks cross-account role ARN
- VPC ID
- Private and public subnet IDs
- Databricks network ID

## Post-deployment notes

After the workspace is created, you may still need to:

- Configure identity federation or workspace access
- Set up Unity Catalog
- Create storage credentials and external locations
- Add private connectivity or additional networking controls if required by your organization
- Tighten IAM policies for production usage

## Cost considerations

This template creates:
- 2 NAT gateways
- 2 public subnets
- 2 private subnets
- 2 S3 buckets

NAT gateways incur ongoing cost. For lower-cost dev or test environments, you may choose to redesign the networking pattern, but this template keeps a more highly available setup.

## Destroying the environment

To remove all resources managed by this template:

```bash
terraform destroy
```

Make sure there is no retained data or dependency that should be preserved before destroy.

## Notes for production hardening

For production use, consider adding:

- Stricter IAM policies
- KMS encryption
- VPC endpoints / PrivateLink
- Centralized logging and monitoring
- Remote state protections and workspace-specific variable management
- More restrictive bucket and security group controls

## License / usage

Use this template as a starting point and adapt it to your organization's standards, naming conventions, and security requirements.
