/**
 * Databricks on AWS workspace provisioning.
 *
 * This template creates:
 * - a Databricks cross-account IAM role
 * - a Databricks workspace root S3 bucket
 * - a raw landing S3 bucket
 * - Databricks account-level credentials and storage configuration
 * - the Databricks workspace itself
 *
 * Production notes:
 * - Keep project_name and environment S3-safe.
 * - Use unique Terraform Cloud workspaces per deployment.
 * - Consider splitting reusable IAM/S3/Databricks logic into modules later.
 */

locals {
  /**
   * Static deployment naming values.
   *
   * Keep these lowercase and S3-safe when they are used in bucket names:
   * - lowercase letters
   * - numbers
   * - hyphens
   */
  project_name   = "<PROJECT_NAME_HERE>"
  environment    = "<ENV_HERE>"
  workspace_name = "<WORKSPACE_NAME_HERE>"

  /**
   * Shared prefix for resource naming.
   * Keep short enough to avoid exceeding S3 bucket length constraints.
   */
  name_prefix = "${local.project_name}-${local.environment}"

  /**
   * Standardized resource tags.
   */
  tags = merge(
    var.base_tags,
    {
      Project     = local.project_name
      Environment = local.environment
      Workload    = "databricks-workspace"
    }
  )
}

/**
 * Random suffix to ensure globally unique S3 bucket names.
 */
resource "random_string" "bucket_suffix" {
  length  = 8
  upper   = false
  special = false
}

/**
 * Databricks-generated trust policy for the AWS cross-account role.
 */
data "databricks_aws_assume_role_policy" "cross_account_trust_policy" {
  provider    = databricks.accounts
  external_id = var.databricks_account_id
}

/**
 * Cross-account IAM role assumed by Databricks into this AWS account.
 */
resource "aws_iam_role" "databricks_cross_account_role" {
  name               = "${local.name_prefix}-databricks-cross-account-role"
  assume_role_policy = data.databricks_aws_assume_role_policy.cross_account_trust_policy.json
  tags               = local.tags
}

/**
 * Databricks-generated permissions policy for the cross-account IAM role.
 */
data "databricks_aws_crossaccount_policy" "cross_account_permissions_policy" {
  provider = databricks.accounts
}

/**
 * Inline permissions attached to the Databricks cross-account role.
 */
resource "aws_iam_role_policy" "databricks_cross_account_role_policy" {
  name   = "${local.name_prefix}-databricks-cross-account-role-policy"
  role   = aws_iam_role.databricks_cross_account_role.id
  policy = data.databricks_aws_crossaccount_policy.cross_account_permissions_policy.json
}

/**
 * IAM is eventually consistent. This wait reduces transient validation failures
 * when Databricks validates the role immediately after it is created.
 */
resource "time_sleep" "wait_for_iam_propagation" {
  depends_on = [
    aws_iam_role.databricks_cross_account_role,
    aws_iam_role_policy.databricks_cross_account_role_policy
  ]

  create_duration = var.iam_propagation_wait
}

/**
 * Workspace root bucket used by Databricks for DBFS root storage.
 */
resource "aws_s3_bucket" "workspace_root_bucket" {
  bucket = "${local.name_prefix}-dbfs-root-${random_string.bucket_suffix.result}"
  tags   = local.tags

  lifecycle {
    prevent_destroy = false
  }
}

/**
 * Enable versioning for the workspace root bucket.
 */
resource "aws_s3_bucket_versioning" "workspace_root_bucket_versioning" {
  bucket = aws_s3_bucket.workspace_root_bucket.id

  versioning_configuration {
    status = "Enabled"
  }
}

/**
 * Enable default SSE-S3 encryption on the workspace root bucket.
 */
resource "aws_s3_bucket_server_side_encryption_configuration" "workspace_root_bucket_encryption" {
  bucket = aws_s3_bucket.workspace_root_bucket.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

/**
 * Block all forms of public access on the workspace root bucket.
 */
resource "aws_s3_bucket_public_access_block" "workspace_root_bucket_public_access" {
  bucket                  = aws_s3_bucket.workspace_root_bucket.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

/**
 * Bucket policy required by Databricks for validating and using the workspace root bucket.
 */
data "aws_iam_policy_document" "workspace_root_bucket_policy_document" {
  statement {
    sid    = "GrantDatabricksAccess"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::414351767826:root"]
    }

    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket",
      "s3:GetBucketLocation"
    ]

    resources = [
      "arn:aws:s3:::${aws_s3_bucket.workspace_root_bucket.bucket}",
      "arn:aws:s3:::${aws_s3_bucket.workspace_root_bucket.bucket}/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalTag/DatabricksAccountId"
      values   = [var.databricks_account_id]
    }
  }

  statement {
    sid    = "PreventDBFSFromAccessingUnityCatalogMetastore"
    effect = "Deny"

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::414351767826:root"]
    }

    actions = ["s3:*"]

    resources = [
      "arn:aws:s3:::${aws_s3_bucket.workspace_root_bucket.bucket}/unity-catalog/*"
    ]
  }
}

/**
 * Attach the required Databricks bucket policy to the workspace root bucket.
 */
resource "aws_s3_bucket_policy" "workspace_root_bucket_policy" {
  bucket = aws_s3_bucket.workspace_root_bucket.id
  policy = data.aws_iam_policy_document.workspace_root_bucket_policy_document.json

  depends_on = [
    aws_s3_bucket_public_access_block.workspace_root_bucket_public_access,
    aws_s3_bucket_server_side_encryption_configuration.workspace_root_bucket_encryption,
    aws_s3_bucket_versioning.workspace_root_bucket_versioning
  ]
}

/**
 * S3 policy propagation wait to reduce transient validation failures
 * during Databricks storage configuration creation.
 */
resource "time_sleep" "wait_for_s3_policy_propagation" {
  depends_on = [aws_s3_bucket_policy.workspace_root_bucket_policy]

  create_duration = var.s3_policy_propagation_wait
}

/**
 * Raw landing bucket for project data ingestion.
 */
resource "aws_s3_bucket" "raw_landing_bucket" {
  bucket = "${local.name_prefix}-raw-landing-${random_string.bucket_suffix.result}"
  tags   = merge(local.tags, { DataLayer = "raw" })

  lifecycle {
    prevent_destroy = false
  }
}

/**
 * Enable versioning for raw landing bucket.
 */
resource "aws_s3_bucket_versioning" "raw_landing_bucket_versioning" {
  bucket = aws_s3_bucket.raw_landing_bucket.id

  versioning_configuration {
    status = "Enabled"
  }
}

/**
 * Enable default SSE-S3 encryption for raw landing bucket.
 */
resource "aws_s3_bucket_server_side_encryption_configuration" "raw_landing_bucket_encryption" {
  bucket = aws_s3_bucket.raw_landing_bucket.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

/**
 * Block public access for raw landing bucket.
 */
resource "aws_s3_bucket_public_access_block" "raw_landing_bucket_public_access" {
  bucket                  = aws_s3_bucket.raw_landing_bucket.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

/**
 * Register the AWS cross-account IAM role with Databricks.
 */
resource "databricks_mws_credentials" "account_credentials" {
  provider         = databricks.accounts
  credentials_name = "${local.name_prefix}-account-credentials"
  role_arn         = aws_iam_role.databricks_cross_account_role.arn

  depends_on = [
    time_sleep.wait_for_iam_propagation
  ]
}

/**
 * Register the workspace root S3 bucket with Databricks account APIs.
 */
resource "databricks_mws_storage_configurations" "workspace_storage_configuration" {
  provider                   = databricks.accounts
  account_id                 = var.databricks_account_id
  storage_configuration_name = "${local.name_prefix}-workspace-storage"
  bucket_name                = aws_s3_bucket.workspace_root_bucket.bucket

  depends_on = [
    time_sleep.wait_for_s3_policy_propagation
  ]
}

/**
 * Create the Databricks workspace.
 */
resource "databricks_mws_workspaces" "workspace" {
  provider                 = databricks.accounts
  account_id               = var.databricks_account_id
  workspace_name           = local.workspace_name
  aws_region               = var.aws_region
  credentials_id           = databricks_mws_credentials.account_credentials.credentials_id
  storage_configuration_id = databricks_mws_storage_configurations.workspace_storage_configuration.storage_configuration_id
  network_id               = databricks_mws_networks.customer_managed_network.network_id

  depends_on = [
    time_sleep.wait_for_iam_propagation,
    time_sleep.wait_for_s3_policy_propagation,
    databricks_mws_credentials.account_credentials,
    databricks_mws_storage_configurations.workspace_storage_configuration,
    databricks_mws_networks.customer_managed_network
  ]
}
