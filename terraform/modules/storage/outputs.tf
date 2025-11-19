# Healthcare Analytics Storage Module Outputs
# Provides bucket information for use by other modules and environments

# ============================================================================
# S3 BUCKET IDENTIFIERS
# ============================================================================

output "data_lake_bucket_id" {
  description = "ID of the data lake S3 bucket for healthcare analytics data"
  value       = aws_s3_bucket.data_lake.id
}

output "data_lake_bucket_arn" {
  description = "ARN of the data lake S3 bucket for IAM policy references"
  value       = aws_s3_bucket.data_lake.arn
}

output "scripts_bucket_id" {
  description = "ID of the scripts S3 bucket for Glue ETL scripts"
  value       = aws_s3_bucket.scripts.id
}

output "scripts_bucket_arn" {
  description = "ARN of the scripts S3 bucket for IAM policy references"
  value       = aws_s3_bucket.scripts.arn
}

output "temp_bucket_id" {
  description = "ID of the temporary files S3 bucket for processing"
  value       = aws_s3_bucket.temp.id
}

output "temp_bucket_arn" {
  description = "ARN of the temporary files S3 bucket for IAM policy references"
  value       = aws_s3_bucket.temp.arn
}

output "logs_bucket_id" {
  description = "ID of the logs S3 bucket for audit and application logs"
  value       = aws_s3_bucket.logs.id
}

output "logs_bucket_arn" {
  description = "ARN of the logs S3 bucket for IAM policy references"
  value       = aws_s3_bucket.logs.arn
}

output "athena_results_bucket_id" {
  description = "ID of the Athena results S3 bucket for query outputs"
  value       = aws_s3_bucket.athena_results.id
}

output "athena_results_bucket_arn" {
  description = "ARN of the Athena results S3 bucket for IAM policy references"
  value       = aws_s3_bucket.athena_results.arn
}

# ============================================================================
# BUCKET CONFIGURATION INFO
# ============================================================================

output "bucket_names" {
  description = "Map of all bucket names for reference by other modules"
  value = {
    data_lake      = aws_s3_bucket.data_lake.id
    scripts        = aws_s3_bucket.scripts.id
    temp           = aws_s3_bucket.temp.id
    logs           = aws_s3_bucket.logs.id
    athena_results = aws_s3_bucket.athena_results.id
  }
}

output "bucket_arns" {
  description = "Map of all bucket ARNs for IAM policy creation"
  value = {
    data_lake      = aws_s3_bucket.data_lake.arn
    scripts        = aws_s3_bucket.scripts.arn
    temp           = aws_s3_bucket.temp.arn
    logs           = aws_s3_bucket.logs.arn
    athena_results = aws_s3_bucket.athena_results.arn
  }
}

# ============================================================================
# SECURITY AND COMPLIANCE INFO
# ============================================================================

output "kms_key_id" {
  description = "KMS key ID used for bucket encryption"
  value       = var.kms_key_id
}

output "encryption_status" {
  description = "Encryption status of all buckets for compliance reporting"
  value = {
    data_lake      = "AES256-KMS"
    scripts        = "AES256-KMS"
    temp           = "AES256-KMS"
    logs           = "AES256-KMS"
    athena_results = "AES256-KMS"
  }
}

# ============================================================================
# LIFECYCLE POLICY INFO
# ============================================================================

output "data_retention_days" {
  description = "Data retention period in days for compliance reporting"
  value       = var.data_retention_days
}

output "lifecycle_policies" {
  description = "Summary of lifecycle policies applied to buckets"
  value = {
    data_lake = {
      intelligent_tiering_days = 30
      glacier_transition_days  = 365
      deep_archive_days       = var.data_retention_days
    }
    temp = {
      expiration_days = var.temp_file_retention_days
    }
    logs = {
      ia_transition_days = 90
      glacier_days      = 365
      expiration_days   = var.log_retention_days
    }
    athena_results = {
      expiration_days = 30
    }
  }
}

# ============================================================================
# BUCKET DOMAIN NAMES FOR APPLICATION CONFIG
# ============================================================================

output "bucket_domain_names" {
  description = "S3 bucket domain names for application configuration"
  value = {
    data_lake      = aws_s3_bucket.data_lake.bucket_domain_name
    scripts        = aws_s3_bucket.scripts.bucket_domain_name
    temp           = aws_s3_bucket.temp.bucket_domain_name
    logs           = aws_s3_bucket.logs.bucket_domain_name
    athena_results = aws_s3_bucket.athena_results.bucket_domain_name
  }
}

output "bucket_regional_domain_names" {
  description = "S3 bucket regional domain names for application configuration"
  value = {
    data_lake      = aws_s3_bucket.data_lake.bucket_regional_domain_name
    scripts        = aws_s3_bucket.scripts.bucket_regional_domain_name
    temp           = aws_s3_bucket.temp.bucket_regional_domain_name
    logs           = aws_s3_bucket.logs.bucket_regional_domain_name
    athena_results = aws_s3_bucket.athena_results.bucket_regional_domain_name
  }
}