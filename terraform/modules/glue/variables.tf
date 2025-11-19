# Healthcare Analytics Glue Module Variables
# Defines input variables for AWS Glue configuration and ETL job management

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
  description = "Common tags to apply to all Glue resources for governance"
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
  description = "AWS region for Glue resources"
  type        = string
  default     = "us-east-1"
}

# ============================================================================
# IAM AND SECURITY
# ============================================================================

variable "glue_service_role_arn" {
  description = "ARN of the IAM role for Glue service execution"
  type        = string
}

variable "kms_key_arn" {
  description = "ARN of the KMS key for Glue encryption (HIPAA compliance)"
  type        = string
}

# ============================================================================
# S3 BUCKET CONFIGURATION
# ============================================================================

variable "data_bucket_name" {
  description = "Name of the S3 bucket containing healthcare data"
  type        = string
}

variable "scripts_bucket_name" {
  description = "Name of the S3 bucket containing Glue ETL scripts"
  type        = string
}

variable "temp_bucket_name" {
  description = "Name of the S3 bucket for temporary Glue files"
  type        = string
}

variable "logs_bucket_name" {
  description = "Name of the S3 bucket for Glue job logs"
  type        = string
}

# ============================================================================
# GLUE JOB CONFIGURATION
# ============================================================================

variable "glue_worker_type" {
  description = "Type of Glue worker instances (G.1X, G.2X, G.025X, etc.)"
  type        = string
  default     = "G.1X"

  validation {
    condition     = contains(["G.025X", "G.1X", "G.2X", "G.4X", "G.8X"], var.glue_worker_type)
    error_message = "Worker type must be one of: G.025X, G.1X, G.2X, G.4X, G.8X."
  }
}

variable "glue_number_of_workers" {
  description = "Number of workers for Glue jobs (cost vs performance trade-off)"
  type        = number
  default     = 10

  validation {
    condition     = var.glue_number_of_workers >= 2 && var.glue_number_of_workers <= 299
    error_message = "Number of workers must be between 2 and 299."
  }
}

variable "glue_job_timeout" {
  description = "Timeout for Glue jobs in minutes"
  type        = number
  default     = 60

  validation {
    condition     = var.glue_job_timeout >= 1 && var.glue_job_timeout <= 10080
    error_message = "Job timeout must be between 1 and 10080 minutes (1 week)."
  }
}

variable "glue_max_retries" {
  description = "Maximum number of retries for failed Glue jobs"
  type        = number
  default     = 2

  validation {
    condition     = var.glue_max_retries >= 0 && var.glue_max_retries <= 10
    error_message = "Max retries must be between 0 and 10."
  }
}

# ============================================================================
# ENVIRONMENT-SPECIFIC CONFIGURATIONS
# ============================================================================

variable "environment_specific_workers" {
  description = "Environment-specific worker configurations"
  type = map(object({
    worker_type       = string
    number_of_workers = number
    timeout_minutes   = number
  }))
  default = {
    dev = {
      worker_type       = "G.1X"
      number_of_workers = 2
      timeout_minutes   = 30
    }
    staging = {
      worker_type       = "G.1X"
      number_of_workers = 5
      timeout_minutes   = 60
    }
    prod = {
      worker_type       = "G.2X"
      number_of_workers = 10
      timeout_minutes   = 120
    }
  }
}

# ============================================================================
# GLUE CRAWLER CONFIGURATION
# ============================================================================

variable "enable_crawler_schedule" {
  description = "Enable automatic scheduling for Glue crawlers"
  type        = bool
  default     = true
}

variable "crawler_schedule_expression" {
  description = "Cron expression for crawler scheduling"
  type        = string
  default     = "cron(0 2 * * ? *)" # Daily at 2 AM
}

variable "glue_connection_name" {
  description = "Name of Glue connection for data sources (optional)"
  type        = string
  default     = ""
}

# ============================================================================
# GLUE WORKFLOW CONFIGURATION
# ============================================================================

variable "enable_glue_workflows" {
  description = "Enable Glue workflows for job orchestration"
  type        = bool
  default     = true
}

variable "workflow_schedule_expression" {
  description = "Cron expression for workflow scheduling"
  type        = string
  default     = "cron(0 4 * * ? *)" # Daily at 4 AM
}

# ============================================================================
# DATA QUALITY CONFIGURATION
# ============================================================================

variable "enable_data_quality_monitoring" {
  description = "Enable continuous data quality monitoring"
  type        = bool
  default     = true
}

variable "data_quality_threshold" {
  description = "Minimum data quality score threshold (0.0 to 1.0)"
  type        = number
  default     = 0.95

  validation {
    condition     = var.data_quality_threshold >= 0.0 && var.data_quality_threshold <= 1.0
    error_message = "Data quality threshold must be between 0.0 and 1.0."
  }
}

variable "quality_rules_s3_path" {
  description = "S3 path containing data quality rules configuration"
  type        = string
  default     = ""
}

# ============================================================================
# HEALTHCARE-SPECIFIC CONFIGURATION
# ============================================================================

variable "enable_phi_detection" {
  description = "Enable PHI (Protected Health Information) detection in ETL jobs"
  type        = bool
  default     = true
}

variable "enable_hipaa_validation" {
  description = "Enable HIPAA compliance validation in data processing"
  type        = bool
  default     = true
}

variable "phi_masking_strategy" {
  description = "Strategy for PHI masking (none, hash, encrypt, redact)"
  type        = string
  default     = "encrypt"

  validation {
    condition     = contains(["none", "hash", "encrypt", "redact"], var.phi_masking_strategy)
    error_message = "PHI masking strategy must be one of: none, hash, encrypt, redact."
  }
}

# ============================================================================
# MONITORING AND ALERTING
# ============================================================================

variable "sns_topic_arn" {
  description = "SNS topic ARN for Glue job notifications and alerts"
  type        = string
  default     = ""
}

variable "enable_cloudwatch_alarms" {
  description = "Enable CloudWatch alarms for Glue job monitoring"
  type        = bool
  default     = true
}

variable "log_retention_days" {
  description = "Number of days to retain Glue job logs in CloudWatch"
  type        = number
  default     = 30

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1827, 3653], var.log_retention_days)
    error_message = "Log retention days must be a valid CloudWatch Logs retention period."
  }
}

variable "enable_detailed_monitoring" {
  description = "Enable detailed CloudWatch monitoring for Glue jobs"
  type        = bool
  default     = false
}

# ============================================================================
# CUSTOM JOB CONFIGURATIONS
# ============================================================================

variable "custom_glue_jobs" {
  description = "Additional custom Glue jobs configuration"
  type = map(object({
    script_location   = string
    description       = string
    worker_type       = string
    number_of_workers = number
    timeout           = number
    max_retries       = number
    arguments         = map(string)
  }))
  default = {}
}

variable "additional_python_modules" {
  description = "Additional Python modules to install in Glue jobs"
  type        = list(string)
  default     = ["great-expectations", "pandas", "numpy", "boto3"]
}

# ============================================================================
# PERFORMANCE OPTIMIZATION
# ============================================================================

variable "enable_job_bookmarks" {
  description = "Enable Glue job bookmarks for incremental processing"
  type        = bool
  default     = true
}

variable "enable_spark_ui" {
  description = "Enable Spark UI for Glue job debugging"
  type        = bool
  default     = true
}

variable "max_concurrent_runs" {
  description = "Maximum number of concurrent runs for each Glue job"
  type        = number
  default     = 1

  validation {
    condition     = var.max_concurrent_runs >= 1 && var.max_concurrent_runs <= 20
    error_message = "Max concurrent runs must be between 1 and 20."
  }
}

# ============================================================================
# COST OPTIMIZATION
# ============================================================================

variable "enable_flex_execution" {
  description = "Enable Glue Flex execution class for cost optimization (non-prod environments)"
  type        = bool
  default     = false
}

variable "auto_scaling_enabled" {
  description = "Enable auto-scaling for Glue jobs"
  type        = bool
  default     = false
}

variable "max_capacity" {
  description = "Maximum capacity for Glue jobs (DPU units)"
  type        = number
  default     = null
}

# ============================================================================
# DATABASE TABLE CONFIGURATIONS
# ============================================================================

variable "partition_projection_enabled" {
  description = "Enable partition projection for Athena query optimization"
  type        = bool
  default     = true
}

variable "table_compression_type" {
  description = "Compression type for Glue table data (gzip, bzip2, snappy)"
  type        = string
  default     = "snappy"

  validation {
    condition     = contains(["none", "gzip", "bzip2", "snappy"], var.table_compression_type)
    error_message = "Compression type must be one of: none, gzip, bzip2, snappy."
  }
}

variable "table_storage_format" {
  description = "Storage format for Glue tables (parquet, orc, avro, json)"
  type        = string
  default     = "parquet"

  validation {
    condition     = contains(["parquet", "orc", "avro", "json", "csv"], var.table_storage_format)
    error_message = "Storage format must be one of: parquet, orc, avro, json, csv."
  }
}