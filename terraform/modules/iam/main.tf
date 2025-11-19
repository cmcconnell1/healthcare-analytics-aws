# Healthcare Analytics IAM Module
# Creates IAM roles, policies, and OIDC integration for secure healthcare data processing
# Implements least-privilege access and HIPAA compliance requirements

# Local variables for consistent policy and role naming
locals {
  # Common tags for all IAM resources
  common_tags = merge(var.tags, {
    Module     = "iam"
    Purpose    = "healthcare-security"
    Compliance = "HIPAA"
  })

  # Role naming convention
  role_prefix = "${var.project_name}-${var.environment}"
}

# ============================================================================
# GITHUB ACTIONS OIDC PROVIDER
# Enables secure authentication from GitHub Actions without long-lived credentials
# ============================================================================

# OIDC provider for GitHub Actions authentication
resource "aws_iam_openid_connect_provider" "github_actions" {
  count = var.enable_github_oidc ? 1 : 0

  url = "https://token.actions.githubusercontent.com"

  # GitHub's thumbprints for OIDC verification
  thumbprint_list = [
    "6938fd4d98bab03faadb97b34396831e3780aea1",
    "1c58a3a8518e8759bf075b76b750d4f2df264fcd"
  ]

  # Audience for GitHub Actions
  client_id_list = ["sts.amazonaws.com"]

  tags = local.common_tags
}

# ============================================================================
# GLUE SERVICE ROLE
# IAM role for AWS Glue jobs to process healthcare data
# ============================================================================

# Trust policy for Glue service
data "aws_iam_policy_document" "glue_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]
    effect  = "Allow"

    principals {
      type        = "Service"
      identifiers = ["glue.amazonaws.com"]
    }
  }
}

# Glue service role for ETL operations
resource "aws_iam_role" "glue_service_role" {
  name               = "${local.role_prefix}-glue-service-role"
  assume_role_policy = data.aws_iam_policy_document.glue_assume_role.json
  tags               = local.common_tags
}

# Attach AWS managed Glue service role policy
resource "aws_iam_role_policy_attachment" "glue_service_role_policy" {
  role       = aws_iam_role.glue_service_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

# Custom policy for S3 access with healthcare data restrictions
data "aws_iam_policy_document" "glue_s3_access" {
  # Read access to scripts bucket
  statement {
    sid    = "ReadGlueScripts"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket"
    ]
    resources = [
      var.scripts_bucket_arn,
      "${var.scripts_bucket_arn}/*"
    ]
  }

  # Read/write access to data lake with encryption requirements
  statement {
    sid    = "DataLakeAccess"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket"
    ]
    resources = [
      var.data_bucket_arn,
      "${var.data_bucket_arn}/*"
    ]

    # Require encryption for all healthcare data operations
    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["aws:kms"]
    }
  }

  # Temporary storage access for processing
  statement {
    sid    = "TempStorageAccess"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket"
    ]
    resources = [
      var.temp_bucket_arn,
      "${var.temp_bucket_arn}/*"
    ]
  }

  # KMS access for encryption/decryption
  statement {
    sid    = "KMSAccess"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:DescribeKey",
      "kms:Encrypt",
      "kms:GenerateDataKey",
      "kms:ReEncrypt*"
    ]
    resources = [var.kms_key_arn]
  }
}

# Attach custom S3 policy to Glue role
resource "aws_iam_role_policy" "glue_s3_policy" {
  name   = "${local.role_prefix}-glue-s3-access"
  role   = aws_iam_role.glue_service_role.id
  policy = data.aws_iam_policy_document.glue_s3_access.json
}

# CloudWatch Logs access for Glue job monitoring
data "aws_iam_policy_document" "glue_logs_access" {
  statement {
    sid    = "CloudWatchLogsAccess"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogGroups",
      "logs:DescribeLogStreams"
    ]
    resources = [
      "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/aws-glue/*"
    ]
  }
}

resource "aws_iam_role_policy" "glue_logs_policy" {
  name   = "${local.role_prefix}-glue-logs-access"
  role   = aws_iam_role.glue_service_role.id
  policy = data.aws_iam_policy_document.glue_logs_access.json
}

# ============================================================================
# GITHUB ACTIONS DEPLOYMENT ROLES (per environment)
# Separate roles for each environment with appropriate permissions
# ============================================================================

# Trust policy for GitHub Actions OIDC
data "aws_iam_policy_document" "github_actions_assume_role" {
  count = var.enable_github_oidc ? 1 : 0

  statement {
    actions = ["sts:AssumeRole"]
    effect  = "Allow"

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github_actions[0].arn]
    }

    # Restrict to specific GitHub repository and branches
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${var.github_org}/${var.github_repo}:ref:refs/heads/main",
        "repo:${var.github_org}/${var.github_repo}:ref:refs/heads/develop",
        "repo:${var.github_org}/${var.github_repo}:environment:${var.environment}"
      ]
    }
  }
}

# GitHub Actions deployment role
resource "aws_iam_role" "github_actions_role" {
  count = var.enable_github_oidc ? 1 : 0

  name               = "${local.role_prefix}-github-actions-role"
  assume_role_policy = data.aws_iam_policy_document.github_actions_assume_role[0].json
  tags               = local.common_tags
}

# Terraform deployment permissions for GitHub Actions
data "aws_iam_policy_document" "github_actions_terraform" {
  count = var.enable_github_oidc ? 1 : 0

  # Terraform state management
  statement {
    sid    = "TerraformStateAccess"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:ListBucket"
    ]
    resources = [
      "arn:aws:s3:::${var.project_name}-terraform-state-${var.environment}",
      "arn:aws:s3:::${var.project_name}-terraform-state-${var.environment}/*"
    ]
  }

  # DynamoDB state locking
  statement {
    sid    = "TerraformStateLocking"
    effect = "Allow"
    actions = [
      "dynamodb:GetItem",
      "dynamodb:PutItem",
      "dynamodb:DeleteItem"
    ]
    resources = [
      "arn:aws:dynamodb:${var.aws_region}:${var.aws_account_id}:table/${var.project_name}-terraform-locks"
    ]
  }

  # Infrastructure management permissions (environment-specific)
  statement {
    sid    = "InfrastructureManagement"
    effect = "Allow"
    actions = [
      # EC2 and VPC
      "ec2:*",
      # RDS
      "rds:*",
      # S3
      "s3:*",
      # IAM (limited)
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:ListRolePolicies",
      "iam:ListAttachedRolePolicies",
      # Glue
      "glue:*",
      # Athena
      "athena:*",
      # KMS
      "kms:*",
      # CloudWatch
      "logs:*",
      "cloudwatch:*"
    ]
    resources = ["*"]

    # Restrict to environment-specific resources
    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }
}

resource "aws_iam_role_policy" "github_actions_terraform_policy" {
  count = var.enable_github_oidc ? 1 : 0

  name   = "${local.role_prefix}-github-actions-terraform"
  role   = aws_iam_role.github_actions_role[0].id
  policy = data.aws_iam_policy_document.github_actions_terraform[0].json
}

# ============================================================================
# ATHENA SERVICE ROLE
# IAM role for Athena query execution with healthcare data access
# ============================================================================

# Trust policy for Athena service
data "aws_iam_policy_document" "athena_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]
    effect  = "Allow"

    principals {
      type        = "Service"
      identifiers = ["athena.amazonaws.com"]
    }
  }
}

# Athena service role
resource "aws_iam_role" "athena_service_role" {
  name               = "${local.role_prefix}-athena-service-role"
  assume_role_policy = data.aws_iam_policy_document.athena_assume_role.json
  tags               = local.common_tags
}

# Athena S3 access policy
data "aws_iam_policy_document" "athena_s3_access" {
  # Read access to data lake for queries
  statement {
    sid    = "QueryDataLake"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket"
    ]
    resources = [
      var.data_bucket_arn,
      "${var.data_bucket_arn}/*"
    ]
  }

  # Write access to query results bucket
  statement {
    sid    = "StoreQueryResults"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket"
    ]
    resources = [
      var.athena_results_bucket_arn,
      "${var.athena_results_bucket_arn}/*"
    ]
  }

  # Glue Data Catalog access
  statement {
    sid    = "GlueDataCatalogAccess"
    effect = "Allow"
    actions = [
      "glue:GetDatabase",
      "glue:GetDatabases",
      "glue:GetTable",
      "glue:GetTables",
      "glue:GetPartition",
      "glue:GetPartitions"
    ]
    resources = ["*"]
  }

  # KMS access for encrypted data
  statement {
    sid    = "KMSAccess"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:DescribeKey"
    ]
    resources = [var.kms_key_arn]
  }
}

resource "aws_iam_role_policy" "athena_s3_policy" {
  name   = "${local.role_prefix}-athena-s3-access"
  role   = aws_iam_role.athena_service_role.id
  policy = data.aws_iam_policy_document.athena_s3_access.json
}

# ============================================================================
# APPLICATION ROLE (for EC2/ECS/Lambda)
# Role for healthcare analytics application with minimal required permissions
# ============================================================================

# Trust policy for application services
data "aws_iam_policy_document" "application_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]
    effect  = "Allow"

    principals {
      type = "Service"
      identifiers = [
        "ec2.amazonaws.com",
        "ecs-tasks.amazonaws.com",
        "lambda.amazonaws.com"
      ]
    }
  }
}

# Application service role
resource "aws_iam_role" "application_role" {
  name               = "${local.role_prefix}-application-role"
  assume_role_policy = data.aws_iam_policy_document.application_assume_role.json
  tags               = local.common_tags
}

# Application permissions - read-only access to healthcare data
data "aws_iam_policy_document" "application_permissions" {
  # Read-only access to processed healthcare data
  statement {
    sid    = "ReadProcessedData"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket"
    ]
    resources = [
      var.data_bucket_arn,
      "${var.data_bucket_arn}/processed/*"
    ]
  }

  # Database access for application
  statement {
    sid    = "DatabaseAccess"
    effect = "Allow"
    actions = [
      "rds:DescribeDBInstances",
      "rds:DescribeDBClusters"
    ]
    resources = ["*"]
  }

  # Secrets Manager access for database credentials
  statement {
    sid    = "SecretsAccess"
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue"
    ]
    resources = [
      "arn:aws:secretsmanager:${var.aws_region}:${var.aws_account_id}:secret:${var.project_name}-${var.environment}-*"
    ]
  }

  # CloudWatch Logs for application logging
  statement {
    sid    = "ApplicationLogging"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogGroups",
      "logs:DescribeLogStreams"
    ]
    resources = [
      "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/healthcare-analytics/*"
    ]
  }

  # KMS access for decryption
  statement {
    sid    = "KMSDecrypt"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:DescribeKey"
    ]
    resources = [var.kms_key_arn]
  }
}

resource "aws_iam_role_policy" "application_policy" {
  name   = "${local.role_prefix}-application-access"
  role   = aws_iam_role.application_role.id
  policy = data.aws_iam_policy_document.application_permissions.json
}

# Instance profile for EC2 instances
resource "aws_iam_instance_profile" "application_instance_profile" {
  name = "${local.role_prefix}-application-instance-profile"
  role = aws_iam_role.application_role.name
  tags = local.common_tags
}