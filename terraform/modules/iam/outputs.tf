# Healthcare Analytics IAM Module Outputs
# Provides IAM role ARNs and identifiers for use by other modules

# ============================================================================
# SERVICE ROLE OUTPUTS
# ============================================================================

output "glue_service_role_arn" {
  description = "ARN of the AWS Glue service role for ETL jobs"
  value       = aws_iam_role.glue_service_role.arn
}

output "glue_service_role_name" {
  description = "Name of the AWS Glue service role"
  value       = aws_iam_role.glue_service_role.name
}

output "athena_service_role_arn" {
  description = "ARN of the Amazon Athena service role for query execution"
  value       = aws_iam_role.athena_service_role.arn
}

output "athena_service_role_name" {
  description = "Name of the Amazon Athena service role"
  value       = aws_iam_role.athena_service_role.name
}

output "application_role_arn" {
  description = "ARN of the application role for healthcare analytics services"
  value       = aws_iam_role.application_role.arn
}

output "application_role_name" {
  description = "Name of the application role"
  value       = aws_iam_role.application_role.name
}

output "application_instance_profile_arn" {
  description = "ARN of the application instance profile for EC2 instances"
  value       = aws_iam_instance_profile.application_instance_profile.arn
}

output "application_instance_profile_name" {
  description = "Name of the application instance profile"
  value       = aws_iam_instance_profile.application_instance_profile.name
}

# ============================================================================
# GITHUB ACTIONS OIDC OUTPUTS
# ============================================================================

output "github_oidc_provider_arn" {
  description = "ARN of the GitHub Actions OIDC provider"
  value       = var.enable_github_oidc ? aws_iam_openid_connect_provider.github_actions[0].arn : ""
}

output "github_actions_role_arn" {
  description = "ARN of the GitHub Actions deployment role"
  value       = var.enable_github_oidc ? aws_iam_role.github_actions_role[0].arn : ""
}

output "github_actions_role_name" {
  description = "Name of the GitHub Actions deployment role"
  value       = var.enable_github_oidc ? aws_iam_role.github_actions_role[0].name : ""
}

# ============================================================================
# ROLE MAPPING FOR EASY REFERENCE
# ============================================================================

output "role_arns" {
  description = "Map of all IAM role ARNs for easy reference"
  value = {
    glue_service    = aws_iam_role.glue_service_role.arn
    athena_service  = aws_iam_role.athena_service_role.arn
    application     = aws_iam_role.application_role.arn
    github_actions  = var.enable_github_oidc ? aws_iam_role.github_actions_role[0].arn : ""
  }
}

output "role_names" {
  description = "Map of all IAM role names for configuration reference"
  value = {
    glue_service    = aws_iam_role.glue_service_role.name
    athena_service  = aws_iam_role.athena_service_role.name
    application     = aws_iam_role.application_role.name
    github_actions  = var.enable_github_oidc ? aws_iam_role.github_actions_role[0].name : ""
  }
}

# ============================================================================
# SECURITY AND COMPLIANCE OUTPUTS
# ============================================================================

output "oidc_provider_enabled" {
  description = "Whether GitHub Actions OIDC provider is enabled"
  value       = var.enable_github_oidc
}

output "github_repository_access" {
  description = "GitHub repository with access to AWS resources"
  value       = var.enable_github_oidc ? "${var.github_org}/${var.github_repo}" : ""
}

output "trusted_github_branches" {
  description = "List of GitHub branches trusted for deployment"
  value       = var.github_branches
}

output "compliance_tags" {
  description = "Compliance tags applied to IAM resources"
  value       = var.compliance_tags
}

# ============================================================================
# CONFIGURATION OUTPUTS FOR APPLICATION USE
# ============================================================================

output "aws_region" {
  description = "AWS region for IAM resources"
  value       = var.aws_region
}

output "aws_account_id" {
  description = "AWS account ID for resource identification"
  value       = var.aws_account_id
}

output "kms_key_arn" {
  description = "KMS key ARN used for encryption access policies"
  value       = var.kms_key_arn
}

# ============================================================================
# TERRAFORM INTEGRATION OUTPUTS
# ============================================================================

output "terraform_state_access_policy" {
  description = "IAM policy for Terraform state management access"
  value = var.enable_github_oidc ? jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "TerraformStateAccess"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:aws:s3:::${var.project_name}-terraform-state-${var.environment}",
          "arn:aws:s3:::${var.project_name}-terraform-state-${var.environment}/*"
        ]
      },
      {
        Sid    = "TerraformStateLocking"
        Effect = "Allow"
        Action = [
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:DeleteItem"
        ]
        Resource = [
          "arn:aws:dynamodb:${var.aws_region}:${var.aws_account_id}:table/${var.project_name}-terraform-locks"
        ]
      }
    ]
  }) : ""
}

# ============================================================================
# HEALTHCARE-SPECIFIC OUTPUTS
# ============================================================================

output "phi_data_access_roles" {
  description = "List of roles with access to PHI data for compliance tracking"
  value = [
    aws_iam_role.glue_service_role.arn,
    aws_iam_role.athena_service_role.arn,
    aws_iam_role.application_role.arn
  ]
}

output "audit_trail_roles" {
  description = "Roles requiring audit trail monitoring for HIPAA compliance"
  value = {
    data_processing = aws_iam_role.glue_service_role.arn
    data_querying   = aws_iam_role.athena_service_role.arn
    application     = aws_iam_role.application_role.arn
    deployment      = var.enable_github_oidc ? aws_iam_role.github_actions_role[0].arn : ""
  }
}

output "encryption_access_roles" {
  description = "Roles with KMS encryption/decryption access"
  value = [
    aws_iam_role.glue_service_role.arn,
    aws_iam_role.athena_service_role.arn,
    aws_iam_role.application_role.arn
  ]
}