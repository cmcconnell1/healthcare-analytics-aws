# Healthcare Analytics Athena Module Variables
# Defines input variables for Athena workgroups, queries, and analytics configuration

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
  description = "Common tags to apply to all Athena resources for governance"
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

variable "aws_account_id" {
  description = "AWS account ID for resource identification"
  type        = string
}

variable "aws_region" {
  description = "AWS region for Athena resources"
  type        = string
  default     = "us-east-1"
}

# ============================================================================
# S3 BUCKET CONFIGURATION
# ============================================================================

variable "athena_results_bucket_name" {
  description = "Name of the S3 bucket for Athena query results"
  type        = string
}

variable "athena_results_bucket_arn" {
  description = "ARN of the S3 bucket for Athena query results"
  type        = string
}

# ============================================================================
# GLUE INTEGRATION
# ============================================================================

variable "glue_database_name" {
  description = "Name of the Glue Data Catalog database for healthcare data"
  type        = string
}

# ============================================================================
# ENCRYPTION AND SECURITY
# ============================================================================

variable "kms_key_arn" {
  description = "ARN of the KMS key for Athena encryption (HIPAA compliance)"
  type        = string
}

variable "authorized_role_arns" {
  description = "List of IAM role ARNs authorized to access Athena query results"
  type        = list(string)
  default     = []
}

# ============================================================================
# ATHENA WORKGROUP CONFIGURATION
# ============================================================================

variable "athena_engine_version" {
  description = "Athena engine version for query execution"
  type        = string
  default     = "AUTO"

  validation {
    condition     = contains(["AUTO", "Athena engine version 1", "Athena engine version 2", "Athena engine version 3"], var.athena_engine_version)
    error_message = "Athena engine version must be AUTO or a valid engine version."
  }
}

variable "athena_execution_role_arn" {
  description = "IAM role ARN for Athena query execution (optional)"
  type        = string
  default     = ""
}

variable "enable_cloudwatch_metrics" {
  description = "Enable CloudWatch metrics publishing for Athena workgroups"
  type        = bool
  default     = true
}

variable "force_destroy_workgroup" {
  description = "Allow Terraform to destroy workgroups (set to true for development)"
  type        = bool
  default     = false
}

# ============================================================================
# DEVELOPMENT WORKGROUP CONFIGURATION
# ============================================================================

variable "create_development_workgroup" {
  description = "Create a separate workgroup for development queries"
  type        = bool
  default     = true
}

variable "dev_bytes_scanned_cutoff" {
  description = "Bytes scanned cutoff per query for development workgroup (cost control)"
  type        = number
  default     = 1073741824 # 1 GB

  validation {
    condition     = var.dev_bytes_scanned_cutoff >= 1048576 # 1 MB minimum
    error_message = "Bytes scanned cutoff must be at least 1 MB (1048576 bytes)."
  }
}

# ============================================================================
# MONITORING AND ALERTING
# ============================================================================

variable "enable_cost_monitoring" {
  description = "Enable CloudWatch alarms for Athena cost monitoring"
  type        = bool
  default     = true
}

variable "enable_failure_monitoring" {
  description = "Enable CloudWatch alarms for Athena query failure monitoring"
  type        = bool
  default     = true
}

variable "enable_cloudwatch_dashboard" {
  description = "Create CloudWatch dashboard for Athena monitoring"
  type        = bool
  default     = true
}

variable "sns_topic_arn" {
  description = "SNS topic ARN for Athena monitoring alerts"
  type        = string
  default     = ""
}

variable "data_scan_alarm_threshold" {
  description = "Threshold for data scan alarm in bytes (cost control)"
  type        = number
  default     = 107374182400 # 100 GB

  validation {
    condition     = var.data_scan_alarm_threshold >= 1073741824 # 1 GB minimum
    error_message = "Data scan alarm threshold must be at least 1 GB."
  }
}

variable "query_failure_threshold" {
  description = "Threshold for query failure alarm (number of failures)"
  type        = number
  default     = 5

  validation {
    condition     = var.query_failure_threshold >= 1
    error_message = "Query failure threshold must be at least 1."
  }
}

# ============================================================================
# QUERY OPTIMIZATION
# ============================================================================

variable "enable_result_caching" {
  description = "Enable Athena query result caching for performance"
  type        = bool
  default     = true
}

variable "query_execution_timeout" {
  description = "Maximum query execution time in minutes"
  type        = number
  default     = 60

  validation {
    condition     = var.query_execution_timeout >= 1 && var.query_execution_timeout <= 43200
    error_message = "Query execution timeout must be between 1 and 43200 minutes."
  }
}

# ============================================================================
# HEALTHCARE-SPECIFIC CONFIGURATION
# ============================================================================

variable "enable_phi_query_logging" {
  description = "Enable detailed query logging for PHI access auditing"
  type        = bool
  default     = true
}

variable "phi_data_retention_days" {
  description = "Retention period for PHI query results in days"
  type        = number
  default     = 30

  validation {
    condition     = var.phi_data_retention_days >= 1 && var.phi_data_retention_days <= 2555
    error_message = "PHI data retention must be between 1 and 2555 days."
  }
}

variable "enable_hipaa_compliance_checks" {
  description = "Enable HIPAA compliance validation for queries"
  type        = bool
  default     = true
}

# ============================================================================
# NAMED QUERIES CONFIGURATION
# ============================================================================

variable "enable_named_queries" {
  description = "Create pre-defined named queries for healthcare analytics"
  type        = bool
  default     = true
}

variable "custom_named_queries" {
  description = "Additional custom named queries to create"
  type = map(object({
    description = string
    query       = string
    database    = optional(string)
  }))
  default = {}
}

# ============================================================================
# PERFORMANCE OPTIMIZATION
# ============================================================================

variable "enable_partition_projection" {
  description = "Enable partition projection for query performance optimization"
  type        = bool
  default     = true
}

variable "enable_columnar_storage_optimization" {
  description = "Optimize queries for columnar storage formats (Parquet, ORC)"
  type        = bool
  default     = true
}

variable "max_concurrent_queries" {
  description = "Maximum number of concurrent queries per workgroup"
  type        = number
  default     = 20

  validation {
    condition     = var.max_concurrent_queries >= 1 && var.max_concurrent_queries <= 1000
    error_message = "Max concurrent queries must be between 1 and 1000."
  }
}

# ============================================================================
# COST OPTIMIZATION
# ============================================================================

variable "result_configuration_output_location_override" {
  description = "Override default output location for query results"
  type        = string
  default     = ""
}

variable "enable_workgroup_cost_controls" {
  description = "Enable workgroup-level cost controls and limits"
  type        = bool
  default     = true
}

variable "monthly_query_cost_limit" {
  description = "Monthly cost limit for queries in USD (0 = no limit)"
  type        = number
  default     = 0

  validation {
    condition     = var.monthly_query_cost_limit >= 0
    error_message = "Monthly cost limit must be non-negative."
  }
}

# ============================================================================
# QUERY RESULT LIFECYCLE
# ============================================================================

variable "query_result_lifecycle_days" {
  description = "Number of days to retain query results before deletion"
  type        = number
  default     = 30

  validation {
    condition     = var.query_result_lifecycle_days >= 1 && var.query_result_lifecycle_days <= 2555
    error_message = "Query result lifecycle must be between 1 and 2555 days."
  }
}

variable "enable_query_result_encryption" {
  description = "Enforce encryption for all query results"
  type        = bool
  default     = true
}

# ============================================================================
# INTEGRATION SETTINGS
# ============================================================================

variable "quicksight_integration_enabled" {
  description = "Enable QuickSight integration for dashboard creation"
  type        = bool
  default     = false
}

variable "tableau_integration_enabled" {
  description = "Enable Tableau integration for external BI tools"
  type        = bool
  default     = false
}

variable "power_bi_integration_enabled" {
  description = "Enable Power BI integration for Microsoft analytics"
  type        = bool
  default     = false
}

# ============================================================================
# ADVANCED SECURITY
# ============================================================================

variable "enable_fine_grained_access_control" {
  description = "Enable fine-grained access control for healthcare data"
  type        = bool
  default     = true
}

variable "data_masking_enabled" {
  description = "Enable data masking for sensitive healthcare information"
  type        = bool
  default     = false
}

variable "audit_trail_enabled" {
  description = "Enable comprehensive audit trail for all query activities"
  type        = bool
  default     = true
}

# ============================================================================
# ENVIRONMENT-SPECIFIC OVERRIDES
# ============================================================================

variable "environment_specific_settings" {
  description = "Environment-specific Athena configuration overrides"
  type = map(object({
    bytes_scanned_cutoff    = optional(number)
    query_timeout_minutes   = optional(number)
    max_concurrent_queries  = optional(number)
    enable_detailed_metrics = optional(bool)
  }))
  default = {}
}