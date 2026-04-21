/**
 * Root Terraform and provider configuration.
 *
 * Best practices:
 * - Pin provider major versions to reduce unexpected breaking changes.
 * - Keep cloud credentials out of .tfvars files.
 * - In Terraform Cloud, set AWS and Databricks secrets as environment variables.
 */

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }

    databricks = {
      source  = "databricks/databricks"
      version = "~> 1.111"
    }

    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }

    time = {
      source  = "hashicorp/time"
      version = "~> 0.12"
    }
  }

  /**
   * Terraform Cloud remote backend.
   * Use one Terraform Cloud workspace per Databricks workspace deployment.
   */
  backend "remote" {
    hostname     = "app.terraform.io"
    organization = "<ORG_HERE>"

    workspaces {
      name = "<WORKSPACE_NAME_HERE>"
    }
  }
}

/**
 * AWS provider for the target AWS account where the Databricks workspace
 * infrastructure will be provisioned.
 */
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      ManagedBy = "Terraform"
      Platform  = "Databricks"
    }
  }
}

/**
 * Databricks account-console provider.
 *
 * This provider is used for account-level APIs such as:
 * - mws_credentials
 * - mws_storage_configurations
 * - mws_networks
 * - mws_workspaces
 */
provider "databricks" {
  alias      = "accounts"
  host       = var.databricks_account_console_host
  account_id = var.databricks_account_id
}
