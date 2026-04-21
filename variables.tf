/**
 * Input variables for Databricks-on-AWS workspace provisioning.
 *
 * Keep only true deployment inputs here.
 * Static naming values such as project_name, environment, and workspace_name
 * are intentionally defined in locals inside dbx.tf.
 */

variable "aws_region" {
  description = "AWS region for Databricks workspace resources."
  type        = string
  default     = "us-east-1"

  validation {
    condition     = length(var.aws_region) > 0
    error_message = "aws_region must not be empty."
  }
}

variable "databricks_account_id" {
  description = "Databricks account ID used for account-level provisioning."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.databricks_account_id) > 0
    error_message = "databricks_account_id must not be empty."
  }
}

variable "databricks_account_console_host" {
  description = "Databricks account console host URL."
  type        = string
  default     = "https://accounts.cloud.databricks.com"

  validation {
    condition     = can(regex("^https://", var.databricks_account_console_host))
    error_message = "databricks_account_console_host must start with https://"
  }
}

variable "base_tags" {
  description = "Base tags applied to all supported resources."
  type        = map(string)
  default = {
    Owner           = "PlatformEngineering"
    CostCenter      = "DataPlatform"
    ManagedBy       = "Terraform"
    Platform        = "Databricks"
    Confidentiality = "Internal"
  }
}

variable "iam_propagation_wait" {
  description = "Wait time to allow AWS IAM propagation before Databricks validates the cross-account role."
  type        = string
  default     = "60s"
}

variable "s3_policy_propagation_wait" {
  description = "Wait time to allow S3 bucket policy propagation before Databricks validates storage."
  type        = string
  default     = "30s"
}

variable "vpc_cidr" {
  description = "CIDR block for the customer-managed Databricks VPC."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block."
  }
}
