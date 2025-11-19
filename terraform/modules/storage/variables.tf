# Healthcare Analytics Storage Module Variables
# Defines input variables for S3 bucket configuration and management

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

variable "kms_key_id" {
  description = "KMS key ID for S3 bucket encryption (HIPAA compliance requirement)"
  type        = string
}

variable "tags" {
  description = "Common tags to apply to all storage resources for governance"
  type        = map(string)
  default = {
    Terraform   = "true"
    Environment = "unknown"
    Owner       = "healthcare-analytics-team"
  }
}

# ============================================================================
# OPTIONAL FEATURES
# ============================================================================

variable "enable_s3_notifications" {
  description = "Enable S3 event notifications for automated data processing"
  type        = bool
  default     = false
}

variable "data_processing_lambda_arn" {
  description = "Lambda function ARN for S3 event processing (required if notifications enabled)"
  type        = string
  default     = ""
}

# ============================================================================
# LIFECYCLE MANAGEMENT
# ============================================================================

variable "data_retention_days" {
  description = "Number of days to retain healthcare data (HIPAA requires minimum 7 years = 2555 days)"
  type        = number
  default     = 2555 # 7 years for healthcare compliance

  validation {
    condition     = var.data_retention_days >= 2555
    error_message = "Healthcare data must be retained for at least 7 years (2555 days) for HIPAA compliance."
  }
}

variable "temp_file_retention_days" {
  description = "Number of days to retain temporary processing files"
  type        = number
  default     = 7

  validation {
    condition     = var.temp_file_retention_days >= 1 && var.temp_file_retention_days <= 30
    error_message = "Temporary file retention must be between 1 and 30 days."
  }
}

variable "log_retention_days" {
  description = "Number of days to retain application and audit logs"
  type        = number
  default     = 2555 # Same as data retention for compliance

  validation {
    condition     = var.log_retention_days >= 365
    error_message = "Log retention must be at least 1 year for compliance auditing."
  }
}

# ============================================================================
# COST OPTIMIZATION
# ============================================================================

variable "enable_intelligent_tiering" {
  description = "Enable S3 Intelligent-Tiering for automatic cost optimization"
  type        = bool
  default     = true
}

variable "transition_to_ia_days" {
  description = "Days after which to transition data to Infrequent Access storage"
  type        = number
  default     = 30

  validation {
    condition     = var.transition_to_ia_days >= 30
    error_message = "Transition to IA must be at least 30 days per AWS requirements."
  }
}

variable "transition_to_glacier_days" {
  description = "Days after which to transition data to Glacier storage"
  type        = number
  default     = 365

  validation {
    condition     = var.transition_to_glacier_days >= 90
    error_message = "Transition to Glacier must be at least 90 days per AWS requirements."
  }
}

# ============================================================================
# SECURITY CONFIGURATION
# ============================================================================

variable "enable_bucket_notifications" {
  description = "Enable CloudWatch notifications for bucket access and changes"
  type        = bool
  default     = true
}

variable "block_public_access" {
  description = "Block all public access to S3 buckets (required for HIPAA)"
  type        = bool
  default     = true

  validation {
    condition     = var.block_public_access == true
    error_message = "Public access must be blocked for HIPAA compliance."
  }
}

variable "enable_versioning" {
  description = "Enable S3 object versioning for data integrity and audit trails"
  type        = bool
  default     = true
}

variable "mfa_delete" {
  description = "Require MFA for object deletion (additional security for production)"
  type        = bool
  default     = false
}

# ============================================================================
# BUCKET-SPECIFIC OVERRIDES
# ============================================================================

variable "custom_bucket_names" {
  description = "Override default bucket names for specific requirements"
  type = object({
    data_lake      = optional(string)
    scripts        = optional(string)
    temp           = optional(string)
    logs           = optional(string)
    athena_results = optional(string)
  })
  default = {}
}

variable "bucket_cors_configuration" {
  description = "CORS configuration for buckets that require web access"
  type = map(object({
    allowed_headers = list(string)
    allowed_methods = list(string)
    allowed_origins = list(string)
    expose_headers  = list(string)
    max_age_seconds = number
  }))
  default = {}
}

# ============================================================================
# MONITORING AND ALERTING
# ============================================================================

variable "enable_access_logging" {
  description = "Enable S3 access logging for security monitoring"
  type        = bool
  default     = true
}

variable "access_log_bucket" {
  description = "S3 bucket for storing access logs (uses logs bucket if not specified)"
  type        = string
  default     = ""
}

variable "cloudwatch_log_group" {
  description = "CloudWatch log group for S3 bucket monitoring"
  type        = string
  default     = ""
}

# ============================================================================
# REPLICATION (for disaster recovery)
# ============================================================================

variable "enable_cross_region_replication" {
  description = "Enable cross-region replication for disaster recovery"
  type        = bool
  default     = false
}

variable "replication_destination_bucket" {
  description = "Destination bucket ARN for cross-region replication"
  type        = string
  default     = ""
}

variable "replication_role_arn" {
  description = "IAM role ARN for cross-region replication"
  type        = string
  default     = ""
}