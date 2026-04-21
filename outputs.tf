/**
 * Useful outputs for downstream workspace configuration.
 */

output "databricks_workspace_id" {
  description = "Databricks workspace ID."
  value       = databricks_mws_workspaces.workspace.workspace_id
}

output "databricks_workspace_url" {
  description = "Databricks workspace URL."
  value       = databricks_mws_workspaces.workspace.workspace_url
}

output "workspace_root_bucket_name" {
  description = "S3 bucket name used for Databricks workspace root storage."
  value       = aws_s3_bucket.workspace_root_bucket.bucket
}

output "raw_landing_bucket_name" {
  description = "S3 bucket name used for raw project data landing."
  value       = aws_s3_bucket.raw_landing_bucket.bucket
}

output "databricks_cross_account_role_arn" {
  description = "ARN of the Databricks cross-account IAM role."
  value       = aws_iam_role.databricks_cross_account_role.arn
}

output "databricks_credentials_id" {
  description = "Databricks account credentials configuration ID."
  value       = databricks_mws_credentials.account_credentials.credentials_id
}

output "unity_catalog_storage_s3_path" {
  description = "Suggested S3 path for Unity Catalog external location."
  value       = "s3://${aws_s3_bucket.raw_landing_bucket.bucket}/${local.project_name}/"
}

output "databricks_vpc_id" {
  description = "VPC ID used for customer-managed Databricks networking."
  value       = aws_vpc.databricks_vpc.id
}

output "databricks_private_subnet_ids" {
  description = "Private subnet IDs used by the Databricks workspace."
  value       = aws_subnet.private[*].id
}

output "databricks_public_subnet_ids" {
  description = "Public subnet IDs used by NAT gateways."
  value       = aws_subnet.public[*].id
}

output "databricks_workspace_security_group_id" {
  description = "Security group ID used by Databricks workspace resources."
  value       = aws_security_group.databricks_workspace.id
}

output "databricks_network_id" {
  description = "Databricks account-level network configuration ID."
  value       = databricks_mws_networks.customer_managed_network.network_id
}
