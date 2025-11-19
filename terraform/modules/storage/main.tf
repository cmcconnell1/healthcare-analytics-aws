# Healthcare Analytics S3 Storage Module
# Creates and configures S3 buckets for healthcare data with HIPAA compliance
# Supports data lake architecture with proper lifecycle management

# Local variables for consistent naming and configuration
locals {
  # Common tags applied to all S3 resources for governance and cost tracking
  common_tags = merge(var.tags, {
    Module     = "storage"
    Purpose    = "healthcare-data-lake"
    Compliance = "HIPAA"
  })

  # Bucket naming convention: {project}-{bucket_type}-{environment}
  bucket_names = {
    data    = "${var.project_name}-data-${var.environment}"
    scripts = "${var.project_name}-scripts-${var.environment}"
    temp    = "${var.project_name}-temp-${var.environment}"
    logs    = "${var.project_name}-logs-${var.environment}"
    athena  = "${var.project_name}-athena-results-${var.environment}"
  }
}

# ============================================================================
# DATA LAKE S3 BUCKET
# Primary storage for healthcare analytics data with versioning and encryption
# ============================================================================

resource "aws_s3_bucket" "data_lake" {
  bucket = local.bucket_names.data
  tags   = local.common_tags
}

# Enable versioning for data integrity and compliance audit requirements
resource "aws_s3_bucket_versioning" "data_lake_versioning" {
  bucket = aws_s3_bucket.data_lake.id
  versioning_configuration {
    status = "Enabled"
  }
}

# Server-side encryption using KMS for HIPAA compliance
resource "aws_s3_bucket_server_side_encryption_configuration" "data_lake_encryption" {
  bucket = aws_s3_bucket.data_lake.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = var.kms_key_id
      sse_algorithm     = "aws:kms"
    }
    # Require encryption for all objects - critical for healthcare data
    bucket_key_enabled = true
  }
}

# Block all public access to prevent accidental PHI exposure
resource "aws_s3_bucket_public_access_block" "data_lake_pab" {
  bucket = aws_s3_bucket.data_lake.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Lifecycle management for cost optimization and compliance retention
resource "aws_s3_bucket_lifecycle_configuration" "data_lake_lifecycle" {
  bucket = aws_s3_bucket.data_lake.id

  rule {
    id     = "healthcare_data_lifecycle"
    status = "Enabled"

    # Transition to Intelligent-Tiering for automatic cost optimization
    transition {
      days          = 30
      storage_class = "INTELLIGENT_TIERING"
    }

    # Archive old data to Glacier for long-term retention (HIPAA requires 7+ years)
    transition {
      days          = 365
      storage_class = "GLACIER"
    }

    # Deep Archive for very old data (cost-effective long-term storage)
    transition {
      days          = 2555 # 7 years - healthcare compliance requirement
      storage_class = "DEEP_ARCHIVE"
    }

    # Delete incomplete multipart uploads to prevent storage waste
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

# ============================================================================
# ETL SCRIPTS S3 BUCKET
# Storage for Glue ETL scripts and processing code
# ============================================================================

resource "aws_s3_bucket" "scripts" {
  bucket = local.bucket_names.scripts
  tags   = local.common_tags
}

resource "aws_s3_bucket_versioning" "scripts_versioning" {
  bucket = aws_s3_bucket.scripts.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "scripts_encryption" {
  bucket = aws_s3_bucket.scripts.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = var.kms_key_id
      sse_algorithm     = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "scripts_pab" {
  bucket = aws_s3_bucket.scripts.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ============================================================================
# TEMPORARY FILES S3 BUCKET
# Storage for Glue job temporary files and intermediate processing results
# ============================================================================

resource "aws_s3_bucket" "temp" {
  bucket = local.bucket_names.temp
  tags   = local.common_tags
}

resource "aws_s3_bucket_server_side_encryption_configuration" "temp_encryption" {
  bucket = aws_s3_bucket.temp.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = var.kms_key_id
      sse_algorithm     = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "temp_pab" {
  bucket = aws_s3_bucket.temp.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Aggressive lifecycle policy for temp bucket to minimize costs
resource "aws_s3_bucket_lifecycle_configuration" "temp_lifecycle" {
  bucket = aws_s3_bucket.temp.id

  rule {
    id     = "temp_file_cleanup"
    status = "Enabled"

    # Delete temporary files after 7 days
    expiration {
      days = 7
    }

    # Clean up incomplete uploads quickly
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}

# ============================================================================
# APPLICATION LOGS S3 BUCKET
# Storage for application logs, CloudTrail logs, and audit information
# ============================================================================

resource "aws_s3_bucket" "logs" {
  bucket = local.bucket_names.logs
  tags   = local.common_tags
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logs_encryption" {
  bucket = aws_s3_bucket.logs.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = var.kms_key_id
      sse_algorithm     = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "logs_pab" {
  bucket = aws_s3_bucket.logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Log retention policy for compliance and cost management
resource "aws_s3_bucket_lifecycle_configuration" "logs_lifecycle" {
  bucket = aws_s3_bucket.logs.id

  rule {
    id     = "log_retention_policy"
    status = "Enabled"

    # Transition to cheaper storage after 90 days
    transition {
      days          = 90
      storage_class = "STANDARD_IA"
    }

    # Archive logs after 1 year
    transition {
      days          = 365
      storage_class = "GLACIER"
    }

    # Keep logs for healthcare compliance period (7 years)
    expiration {
      days = 2555
    }
  }
}

# ============================================================================
# ATHENA QUERY RESULTS S3 BUCKET
# Storage for Athena query results and temporary query data
# ============================================================================

resource "aws_s3_bucket" "athena_results" {
  bucket = local.bucket_names.athena
  tags   = local.common_tags
}

resource "aws_s3_bucket_server_side_encryption_configuration" "athena_encryption" {
  bucket = aws_s3_bucket.athena_results.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = var.kms_key_id
      sse_algorithm     = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "athena_pab" {
  bucket = aws_s3_bucket.athena_results.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Clean up Athena results after reasonable time to control costs
resource "aws_s3_bucket_lifecycle_configuration" "athena_lifecycle" {
  bucket = aws_s3_bucket.athena_results.id

  rule {
    id     = "athena_results_cleanup"
    status = "Enabled"

    # Delete query results after 30 days (can be re-run if needed)
    expiration {
      days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}

# ============================================================================
# BUCKET NOTIFICATIONS (Optional)
# Configure S3 event notifications for data processing automation
# ============================================================================

# Notification for new data files to trigger processing
resource "aws_s3_bucket_notification" "data_lake_notification" {
  count  = var.enable_s3_notifications ? 1 : 0
  bucket = aws_s3_bucket.data_lake.id

  # Trigger when new objects are created in raw data prefix
  lambda_function {
    lambda_function_arn = var.data_processing_lambda_arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "raw/"
    filter_suffix       = ".csv"
  }

  depends_on = [aws_s3_bucket.data_lake]
}