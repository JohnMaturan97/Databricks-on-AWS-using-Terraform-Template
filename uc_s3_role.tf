/**
 * Dedicated S3 / Unity Catalog role resources.
 *
 * This file is intentionally separate so the original Databricks workspace
 * provisioning code can remain unchanged.
 *
 * Assumptions:
 * - local.project_name, local.environment, local.name_prefix, and local.tags
 *   already exist in dbx.tf.
 *
 * Flow:
 * 1. Terraform creates this IAM role with a temporary bootstrap trust policy.
 * 2. You use the output role ARN in Databricks when creating the storage credential.
 * 3. Databricks gives you the final trust policy.
 * 4. You replace the bootstrap trust policy in AWS with the Databricks-provided one.
 */

locals {
  unity_catalog_storage_role_name   = "${local.name_prefix}-uc-storage-role"
  unity_catalog_storage_policy_name = "${local.name_prefix}-uc-storage-policy"
}

data "aws_caller_identity" "current" {}

/**
 * Dedicated IAM role for S3 / Unity Catalog access.
 *
 * IMPORTANT:
 * This bootstrap trust policy uses the current AWS account root only.
 * It is temporary and only exists so the role can be created successfully.
 */
resource "aws_iam_role" "unity_catalog_storage_role" {
  name = local.unity_catalog_storage_role_name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "BootstrapTrustCurrentAccountRoot"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = merge(
    local.tags,
    {
      Workload = "unity-catalog-storage"
    }
  )
}

/**
 * Broad policy for personal-project testing.
 *
 * This grants full access across all resources for the listed services.
 */
data "aws_iam_policy_document" "unity_catalog_storage_policy_document" {
  statement {
    sid    = "AllowAllS3"
    effect = "Allow"

    actions = [
      "s3:*"
    ]

    resources = ["*"]
  }

  statement {
    sid    = "AllowAllSNS"
    effect = "Allow"

    actions = [
      "sns:*"
    ]

    resources = ["*"]
  }

  statement {
    sid    = "AllowAllCloudWatch"
    effect = "Allow"

    actions = [
      "cloudwatch:*",
      "logs:*"
    ]

    resources = ["*"]
  }

  statement {
    sid    = "AllowAllEventBridge"
    effect = "Allow"

    actions = [
      "events:*"
    ]

    resources = ["*"]
  }

  statement {
    sid    = "AllowAllEC2"
    effect = "Allow"

    actions = [
      "ec2:*"
    ]

    resources = ["*"]
  }

  statement {
    sid    = "AllowAllLambda"
    effect = "Allow"

    actions = [
      "lambda:*"
    ]

    resources = ["*"]
  }

  statement {
    sid    = "AllowAllSES"
    effect = "Allow"

    actions = [
      "ses:*"
    ]

    resources = ["*"]
  }

  statement {
    sid    = "AllowAllSQS"
    effect = "Allow"

    actions = [
      "sqs:*"
    ]

    resources = ["*"]
  }
}

resource "aws_iam_policy" "unity_catalog_storage_policy" {
  name   = local.unity_catalog_storage_policy_name
  policy = data.aws_iam_policy_document.unity_catalog_storage_policy_document.json

  tags = merge(
    local.tags,
    {
      Workload = "unity-catalog-storage"
    }
  )
}

resource "aws_iam_role_policy_attachment" "unity_catalog_storage_role_policy_attachment" {
  role       = aws_iam_role.unity_catalog_storage_role.name
  policy_arn = aws_iam_policy.unity_catalog_storage_policy.arn
}

output "unity_catalog_storage_role_arn" {
  description = "ARN of the dedicated Unity Catalog storage role."
  value       = aws_iam_role.unity_catalog_storage_role.arn
}
