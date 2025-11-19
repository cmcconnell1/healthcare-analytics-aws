# Healthcare Analytics AWS Glue Module
# Creates and manages Glue Data Catalog, ETL jobs, and crawlers for healthcare data processing
# Implements HIPAA-compliant data processing with proper security and monitoring

# Local variables for consistent resource naming and configuration
locals {
  # Common tags for all Glue resources
  common_tags = merge(var.tags, {
    Module     = "glue"
    Purpose    = "healthcare-etl"
    Compliance = "HIPAA"
  })

  # Resource naming convention
  resource_prefix = "${var.project_name}-${var.environment}"

  # Common Glue job arguments for healthcare compliance
  common_glue_arguments = {
    "--job-language"                     = "python"
    "--job-bookmark-option"              = "job-bookmark-enable"
    "--enable-metrics"                   = ""
    "--enable-continuous-cloudwatch-log" = "true"
    "--enable-spark-ui"                  = "true"
    "--spark-event-logs-path"            = "s3://${var.logs_bucket_name}/spark-logs/"
    "--TempDir"                          = "s3://${var.temp_bucket_name}/glue-temp/"
    "--enable-glue-datacatalog"          = ""
    "--additional-python-modules"        = "great-expectations,pandas,numpy"
  }
}

# ============================================================================
# GLUE DATA CATALOG DATABASE
# Central metadata repository for healthcare data assets
# ============================================================================

resource "aws_glue_catalog_database" "healthcare_analytics" {
  name        = "${local.resource_prefix}-database"
  description = "Healthcare analytics data catalog database for ${var.environment} environment"

  # Store metadata in S3 for backup and versioning
  catalog_id = var.aws_account_id

  # Additional metadata for healthcare compliance
  parameters = {
    "classification"     = "healthcare-data"
    "environment"        = var.environment
    "data-classification" = "PHI"
    "retention-policy"   = "7-years"
    "created-by"         = "terraform"
    "compliance-framework" = "HIPAA"
  }

  tags = local.common_tags
}

# ============================================================================
# GLUE SECURITY CONFIGURATION
# Encryption and security settings for all Glue resources
# ============================================================================

resource "aws_glue_security_configuration" "healthcare_security" {
  name = "${local.resource_prefix}-security-config"

  encryption_configuration {
    # Encrypt CloudWatch logs
    cloudwatch_encryption {
      cloudwatch_encryption_mode = "SSE-KMS"
      kms_key_arn                = var.kms_key_arn
    }

    # Encrypt job bookmarks
    job_bookmarks_encryption {
      job_bookmarks_encryption_mode = "CSE-KMS"
      kms_key_arn                   = var.kms_key_arn
    }

    # Encrypt S3 data
    s3_encryption {
      s3_encryption_mode = "SSE-KMS"
      kms_key_arn        = var.kms_key_arn
    }
  }

  tags = local.common_tags
}

# ============================================================================
# CLAIMS PROCESSING ETL JOB
# Primary ETL job for healthcare claims data processing
# ============================================================================

resource "aws_glue_job" "claims_processing" {
  name              = "${local.resource_prefix}-claims-etl"
  description       = "Healthcare claims data processing ETL job with validation and enrichment"
  role_arn          = var.glue_service_role_arn
  glue_version      = "4.0"
  worker_type       = var.glue_worker_type
  number_of_workers = var.glue_number_of_workers
  timeout           = var.glue_job_timeout
  max_retries       = var.glue_max_retries

  # Security configuration for HIPAA compliance
  security_configuration = aws_glue_security_configuration.healthcare_security.name

  command {
    name            = "glueetl"
    script_location = "s3://${var.scripts_bucket_name}/claims_processing_etl.py"
    python_version  = "3"
  }

  # Job-specific arguments for claims processing
  default_arguments = merge(local.common_glue_arguments, {
    "--INPUT_DATABASE"         = aws_glue_catalog_database.healthcare_analytics.name
    "--INPUT_TABLE"           = "claims_raw"
    "--OUTPUT_DATABASE"       = aws_glue_catalog_database.healthcare_analytics.name
    "--OUTPUT_TABLE"          = "claims_processed"
    "--DATA_BUCKET"           = var.data_bucket_name
    "--VALIDATION_RULES_PATH" = "s3://${var.scripts_bucket_name}/validation_rules/claims_validation.json"
    "--ENABLE_DATA_QUALITY"   = "true"
    "--ENABLE_PHI_DETECTION"  = "true"
    "--ENVIRONMENT"           = var.environment
  })

  # Execution class for cost optimization
  execution_class = var.environment == "prod" ? "STANDARD" : "FLEX"

  tags = local.common_tags
}

# ============================================================================
# PATIENT ANALYTICS ETL JOB
# ETL job for patient data aggregation and risk scoring
# ============================================================================

resource "aws_glue_job" "patient_analytics" {
  name              = "${local.resource_prefix}-patient-analytics-etl"
  description       = "Patient analytics ETL job for risk scoring and population health insights"
  role_arn          = var.glue_service_role_arn
  glue_version      = "4.0"
  worker_type       = var.glue_worker_type
  number_of_workers = var.glue_number_of_workers
  timeout           = var.glue_job_timeout
  max_retries       = var.glue_max_retries

  security_configuration = aws_glue_security_configuration.healthcare_security.name

  command {
    name            = "glueetl"
    script_location = "s3://${var.scripts_bucket_name}/patient_analytics_etl.py"
    python_version  = "3"
  }

  default_arguments = merge(local.common_glue_arguments, {
    "--INPUT_DATABASE"      = aws_glue_catalog_database.healthcare_analytics.name
    "--CLAIMS_TABLE"        = "claims_processed"
    "--PATIENTS_TABLE"      = "patients_raw"
    "--OUTPUT_DATABASE"     = aws_glue_catalog_database.healthcare_analytics.name
    "--OUTPUT_TABLE"        = "patient_analytics"
    "--DATA_BUCKET"         = var.data_bucket_name
    "--RISK_MODEL_PATH"     = "s3://${var.scripts_bucket_name}/models/patient_risk_model.pkl"
    "--ENABLE_ML_SCORING"   = "true"
    "--ENVIRONMENT"         = var.environment
  })

  execution_class = var.environment == "prod" ? "STANDARD" : "FLEX"

  tags = local.common_tags
}

# ============================================================================
# DATA QUALITY MONITORING JOB
# Dedicated job for continuous data quality monitoring
# ============================================================================

resource "aws_glue_job" "data_quality_monitor" {
  name              = "${local.resource_prefix}-data-quality-monitor"
  description       = "Data quality monitoring job for healthcare analytics pipeline"
  role_arn          = var.glue_service_role_arn
  glue_version      = "4.0"
  worker_type       = "G.1X"
  number_of_workers = 2
  timeout           = 60
  max_retries       = 1

  security_configuration = aws_glue_security_configuration.healthcare_security.name

  command {
    name            = "glueetl"
    script_location = "s3://${var.scripts_bucket_name}/data_quality_monitor.py"
    python_version  = "3"
  }

  default_arguments = merge(local.common_glue_arguments, {
    "--DATABASE_NAME"           = aws_glue_catalog_database.healthcare_analytics.name
    "--QUALITY_RULES_PATH"      = "s3://${var.scripts_bucket_name}/quality_rules/"
    "--NOTIFICATION_TOPIC_ARN"  = var.sns_topic_arn
    "--QUALITY_THRESHOLD"       = "0.95"
    "--ENABLE_HIPAA_VALIDATION" = "true"
    "--ENVIRONMENT"             = var.environment
  })

  execution_class = "FLEX"

  tags = local.common_tags
}

# ============================================================================
# GLUE CRAWLERS
# Automated schema discovery for healthcare data sources
# ============================================================================

# Crawler for raw claims data
resource "aws_glue_crawler" "claims_raw_crawler" {
  database_name = aws_glue_catalog_database.healthcare_analytics.name
  name          = "${local.resource_prefix}-claims-raw-crawler"
  role          = var.glue_service_role_arn
  description   = "Crawler for raw healthcare claims data discovery"

  # Scan raw claims data in S3
  s3_target {
    path            = "s3://${var.data_bucket_name}/raw/claims/"
    exclusions      = ["**/_SUCCESS", "**/.DS_Store"]
    connection_name = var.glue_connection_name
  }

  # Security configuration
  security_configuration = aws_glue_security_configuration.healthcare_security.name

  # Crawler configuration for healthcare data
  configuration = jsonencode({
    "Version" : 1.0,
    "CrawlerOutput" : {
      "Partitions" : {
        "AddOrUpdateBehavior" : "InheritFromTable"
      },
      "Tables" : {
        "AddOrUpdateBehavior" : "MergeNewColumns"
      }
    },
    "Grouping" : {
      "TableGroupingPolicy" : "CombineCompatibleSchemas"
    }
  })

  # Schedule crawler to run daily
  schedule = var.enable_crawler_schedule ? "cron(0 2 * * ? *)" : null

  # Schema change policy for data evolution
  schema_change_policy {
    update_behavior = "UPDATE_IN_DATABASE"
    delete_behavior = "LOG"
  }

  tags = local.common_tags
}

# Crawler for patient data
resource "aws_glue_crawler" "patients_raw_crawler" {
  database_name = aws_glue_catalog_database.healthcare_analytics.name
  name          = "${local.resource_prefix}-patients-raw-crawler"
  role          = var.glue_service_role_arn
  description   = "Crawler for raw patient data discovery"

  s3_target {
    path            = "s3://${var.data_bucket_name}/raw/patients/"
    exclusions      = ["**/_SUCCESS", "**/.DS_Store"]
    connection_name = var.glue_connection_name
  }

  security_configuration = aws_glue_security_configuration.healthcare_security.name

  configuration = jsonencode({
    "Version" : 1.0,
    "CrawlerOutput" : {
      "Partitions" : {
        "AddOrUpdateBehavior" : "InheritFromTable"
      },
      "Tables" : {
        "AddOrUpdateBehavior" : "MergeNewColumns"
      }
    }
  })

  schedule = var.enable_crawler_schedule ? "cron(0 3 * * ? *)" : null

  schema_change_policy {
    update_behavior = "UPDATE_IN_DATABASE"
    delete_behavior = "LOG"
  }

  tags = local.common_tags
}

# ============================================================================
# GLUE TRIGGERS
# Automated workflow orchestration for ETL jobs
# ============================================================================

# Trigger for claims processing workflow
resource "aws_glue_trigger" "claims_processing_workflow" {
  count = var.enable_glue_workflows ? 1 : 0

  name        = "${local.resource_prefix}-claims-workflow-trigger"
  description = "Trigger for automated claims processing workflow"
  type        = "SCHEDULED"
  schedule    = "cron(0 4 * * ? *)" # Run at 4 AM daily

  actions {
    job_name = aws_glue_job.claims_processing.name
    arguments = {
      "--job-bookmark-option" = "job-bookmark-enable"
      "--PROCESSING_DATE"     = "$${format('%Y-%m-%d', now())}"
    }
  }

  # Optional: Add condition to check if crawler completed successfully
  predicate {
    conditions {
      logical_operator = "EQUALS"
      crawler_name     = aws_glue_crawler.claims_raw_crawler.name
      crawl_state      = "SUCCEEDED"
    }
  }

  tags = local.common_tags
}

# Trigger for patient analytics (depends on claims processing)
resource "aws_glue_trigger" "patient_analytics_workflow" {
  count = var.enable_glue_workflows ? 1 : 0

  name        = "${local.resource_prefix}-patient-analytics-trigger"
  description = "Trigger for patient analytics after claims processing"
  type        = "CONDITIONAL"

  actions {
    job_name = aws_glue_job.patient_analytics.name
  }

  # Wait for claims processing to complete
  predicate {
    conditions {
      logical_operator = "EQUALS"
      job_name         = aws_glue_job.claims_processing.name
      state           = "SUCCEEDED"
    }
  }

  tags = local.common_tags
}

# ============================================================================
# GLUE WORKFLOW
# Complete workflow orchestration for healthcare data pipeline
# ============================================================================

resource "aws_glue_workflow" "healthcare_data_pipeline" {
  count = var.enable_glue_workflows ? 1 : 0

  name        = "${local.resource_prefix}-healthcare-pipeline"
  description = "Complete healthcare analytics data processing workflow"

  default_run_properties = {
    "Environment"           = var.environment
    "DataClassification"    = "PHI"
    "ComplianceFramework"   = "HIPAA"
    "ProcessingDate"        = "$${format('%Y-%m-%d', now())}"
  }

  tags = local.common_tags
}

# ============================================================================
# CLOUDWATCH LOG GROUPS
# Centralized logging for Glue jobs monitoring
# ============================================================================

resource "aws_cloudwatch_log_group" "glue_jobs" {
  name              = "/aws-glue/${local.resource_prefix}"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn

  tags = merge(local.common_tags, {
    Purpose = "glue-job-logging"
  })
}

# ============================================================================
# CLOUDWATCH ALARMS
# Monitoring and alerting for Glue job health
# ============================================================================

# Alarm for Glue job failures
resource "aws_cloudwatch_metric_alarm" "glue_job_failures" {
  alarm_name          = "${local.resource_prefix}-glue-job-failures"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"
  metric_name         = "glue.driver.aggregate.numFailedTasks"
  namespace           = "AWS/Glue"
  period              = "300"
  statistic           = "Sum"
  threshold           = "0"
  alarm_description   = "This metric monitors Glue job failures for healthcare data processing"
  alarm_actions       = var.sns_topic_arn != "" ? [var.sns_topic_arn] : []

  dimensions = {
    JobName = aws_glue_job.claims_processing.name
  }

  tags = local.common_tags
}

# Alarm for data quality issues
resource "aws_cloudwatch_metric_alarm" "data_quality_issues" {
  alarm_name          = "${local.resource_prefix}-data-quality-issues"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = "1"
  metric_name         = "DataQualityScore"
  namespace           = "Healthcare/DataQuality"
  period              = "3600"
  statistic           = "Average"
  threshold           = "0.95"
  alarm_description   = "This metric monitors data quality score for healthcare analytics"
  alarm_actions       = var.sns_topic_arn != "" ? [var.sns_topic_arn] : []

  tags = local.common_tags
}