# Healthcare Analytics IAM Module Variables
# Defines input variables for IAM roles, policies, and security configuration

variable "project_name" {
  description = "Name of the healthcare analytics project for resource naming"
  type        = string
  default     = "healthcare-analytics"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.project_name))
    error_message = "Project name must contain only lowercase letters, numbers, and hyphens."
  }
}

variable "environment" {
  description = "Environment name (dev, staging, prod) for resource isolation"
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "tags" {
  description = "Common tags to apply to all IAM resources for governance"
  type        = map(string)
  default = {
    Terraform   = "true"
    Environment = "unknown"
    Owner       = "healthcare-analytics-team"
  }
}

# ============================================================================
# AWS CONFIGURATION
# ============================================================================

variable "aws_region" {
  description = "AWS region for resource deployment"
  type        = string
  default     = "us-east-1"
}

variable "aws_account_id" {
  description = "AWS account ID for resource ARN construction"
  type        = string
}

# ============================================================================
# S3 BUCKET ARNS (from storage module)
# ============================================================================

variable "data_bucket_arn" {
  description = "ARN of the data lake S3 bucket"
  type        = string
}

variable "scripts_bucket_arn" {
  description = "ARN of the scripts S3 bucket"
  type        = string
}

variable "temp_bucket_arn" {
  description = "ARN of the temporary files S3 bucket"
  type        = string
}

variable "logs_bucket_arn" {
  description = "ARN of the logs S3 bucket"
  type        = string
}

variable "athena_results_bucket_arn" {
  description = "ARN of the Athena results S3 bucket"
  type        = string
}

# ============================================================================
# ENCRYPTION CONFIGURATION
# ============================================================================

variable "kms_key_arn" {
  description = "ARN of the KMS key for healthcare data encryption"
  type        = string
}

# ============================================================================
# GITHUB ACTIONS OIDC CONFIGURATION
# ============================================================================

variable "enable_github_oidc" {
  description = "Enable GitHub Actions OIDC provider and roles"
  type        = bool
  default     = true
}

variable "github_org" {
  description = "GitHub organization name for OIDC trust policy"
  type        = string
  default     = ""

  validation {
    condition     = var.github_org != "" || var.enable_github_oidc == false
    error_message = "GitHub organization must be specified when OIDC is enabled."
  }
}

variable "github_repo" {
  description = "GitHub repository name for OIDC trust policy"
  type        = string
  default     = ""

  validation {
    condition     = var.github_repo != "" || var.enable_github_oidc == false
    error_message = "GitHub repository must be specified when OIDC is enabled."
  }
}

variable "github_branches" {
  description = "List of GitHub branches allowed to assume roles"
  type        = list(string)
  default     = ["main", "develop"]
}

variable "github_environments" {
  description = "List of GitHub environments allowed to assume roles"
  type        = list(string)
  default     = ["dev", "staging", "prod"]
}

# ============================================================================
# SERVICE ROLE CONFIGURATION
# ============================================================================

variable "enable_glue_role" {
  description = "Create IAM role for AWS Glue service"
  type        = bool
  default     = true
}

variable "enable_athena_role" {
  description = "Create IAM role for Amazon Athena service"
  type        = bool
  default     = true
}

variable "enable_application_role" {
  description = "Create IAM role for healthcare analytics application"
  type        = bool
  default     = true
}

# ============================================================================
# SECURITY POLICIES
# ============================================================================

variable "require_mfa" {
  description = "Require MFA for sensitive operations"
  type        = bool
  default     = false # Set to true for production environments
}

variable "max_session_duration" {
  description = "Maximum session duration in seconds for assumed roles"
  type        = number
  default     = 3600 # 1 hour

  validation {
    condition     = var.max_session_duration >= 3600 && var.max_session_duration <= 43200
    error_message = "Session duration must be between 1 hour (3600) and 12 hours (43200)."
  }
}

variable "force_destroy_roles" {
  description = "Allow Terraform to destroy roles that have attached policies"
  type        = bool
  default     = false
}

# ============================================================================
# CUSTOM POLICY DOCUMENTS
# ============================================================================

variable "additional_glue_policies" {
  description = "Additional IAM policy ARNs to attach to Glue role"
  type        = list(string)
  default     = []
}

variable "additional_application_policies" {
  description = "Additional IAM policy ARNs to attach to application role"
  type        = list(string)
  default     = []
}

variable "custom_trust_policies" {
  description = "Custom trust policy documents for specific services"
  type = map(object({
    services    = list(string)
    conditions  = map(map(list(string)))
  }))
  default = {}
}

# ============================================================================
# CROSS-ACCOUNT ACCESS
# ============================================================================

variable "cross_account_role_arns" {
  description = "List of cross-account role ARNs allowed to assume roles"
  type        = list(string)
  default     = []
}

variable "trusted_aws_accounts" {
  description = "List of AWS account IDs trusted for cross-account access"
  type        = list(string)
  default     = []
}

# ============================================================================
# COMPLIANCE AND AUDIT
# ============================================================================

variable "enable_cloudtrail_integration" {
  description = "Enable CloudTrail integration for IAM audit logging"
  type        = bool
  default     = true
}

variable "cloudtrail_log_group_arn" {
  description = "CloudWatch log group ARN for CloudTrail logs"
  type        = string
  default     = ""
}

variable "compliance_tags" {
  description = "Additional tags for compliance and governance requirements"
  type        = map(string)
  default = {
    "Data-Classification" = "PHI"
    "Compliance-Framework" = "HIPAA"
    "Security-Level" = "High"
  }
}

# ============================================================================
# PERMISSION BOUNDARIES
# ============================================================================

variable "permission_boundary_arn" {
  description = "IAM permission boundary to apply to all roles"
  type        = string
  default     = ""
}

variable "enable_permission_boundaries" {
  description = "Apply permission boundaries to all IAM roles"
  type        = bool
  default     = false
}

# ============================================================================
# ROLE-SPECIFIC OVERRIDES
# ============================================================================

variable "glue_role_name_override" {
  description = "Override default name for Glue service role"
  type        = string
  default     = ""
}

variable "github_role_name_override" {
  description = "Override default name for GitHub Actions role"
  type        = string
  default     = ""
}

variable "application_role_name_override" {
  description = "Override default name for application role"
  type        = string
  default     = ""
}

variable "custom_role_policies" {
  description = "Custom inline policies for specific roles"
  type = map(object({
    policy_document = string
    description     = string
  }))
  default = {}
}