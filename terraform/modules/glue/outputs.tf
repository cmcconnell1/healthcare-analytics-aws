# Healthcare Analytics Glue Module Outputs
# Provides Glue resource identifiers and configuration for use by other modules

# ============================================================================
# GLUE DATA CATALOG OUTPUTS
# ============================================================================

output "glue_catalog_database_name" {
  description = "Name of the Glue Data Catalog database for healthcare analytics"
  value       = aws_glue_catalog_database.healthcare_analytics.name
}

output "glue_catalog_database_arn" {
  description = "ARN of the Glue Data Catalog database"
  value       = aws_glue_catalog_database.healthcare_analytics.arn
}

output "glue_security_configuration_name" {
  description = "Name of the Glue security configuration for HIPAA compliance"
  value       = aws_glue_security_configuration.healthcare_security.name
}

# ============================================================================
# GLUE JOBS OUTPUTS
# ============================================================================

output "glue_job_names" {
  description = "Map of all Glue job names for orchestration and monitoring"
  value = {
    claims_processing     = aws_glue_job.claims_processing.name
    patient_analytics     = aws_glue_job.patient_analytics.name
    data_quality_monitor  = aws_glue_job.data_quality_monitor.name
  }
}

output "glue_job_arns" {
  description = "Map of all Glue job ARNs for IAM policies and monitoring"
  value = {
    claims_processing     = aws_glue_job.claims_processing.arn
    patient_analytics     = aws_glue_job.patient_analytics.arn
    data_quality_monitor  = aws_glue_job.data_quality_monitor.arn
  }
}

output "claims_processing_job_name" {
  description = "Name of the claims processing Glue job"
  value       = aws_glue_job.claims_processing.name
}

output "patient_analytics_job_name" {
  description = "Name of the patient analytics Glue job"
  value       = aws_glue_job.patient_analytics.name
}

output "data_quality_monitor_job_name" {
  description = "Name of the data quality monitoring Glue job"
  value       = aws_glue_job.data_quality_monitor.name
}

# ============================================================================
# GLUE CRAWLERS OUTPUTS
# ============================================================================

output "glue_crawler_names" {
  description = "Map of all Glue crawler names for data discovery"
  value = {
    claims_raw_crawler   = aws_glue_crawler.claims_raw_crawler.name
    patients_raw_crawler = aws_glue_crawler.patients_raw_crawler.name
  }
}

output "glue_crawler_arns" {
  description = "Map of all Glue crawler ARNs for monitoring"
  value = {
    claims_raw_crawler   = aws_glue_crawler.claims_raw_crawler.arn
    patients_raw_crawler = aws_glue_crawler.patients_raw_crawler.arn
  }
}

output "claims_crawler_name" {
  description = "Name of the claims data crawler"
  value       = aws_glue_crawler.claims_raw_crawler.name
}

output "patients_crawler_name" {
  description = "Name of the patients data crawler"
  value       = aws_glue_crawler.patients_raw_crawler.name
}

# ============================================================================
# GLUE WORKFLOW OUTPUTS
# ============================================================================

output "glue_workflow_name" {
  description = "Name of the healthcare data pipeline workflow"
  value       = var.enable_glue_workflows ? aws_glue_workflow.healthcare_data_pipeline[0].name : ""
}

output "glue_workflow_arn" {
  description = "ARN of the healthcare data pipeline workflow"
  value       = var.enable_glue_workflows ? aws_glue_workflow.healthcare_data_pipeline[0].arn : ""
}

output "glue_trigger_names" {
  description = "Map of Glue trigger names for workflow orchestration"
  value = var.enable_glue_workflows ? {
    claims_processing_trigger = aws_glue_trigger.claims_processing_workflow[0].name
    patient_analytics_trigger = aws_glue_trigger.patient_analytics_workflow[0].name
  } : {}
}

# ============================================================================
# MONITORING OUTPUTS
# ============================================================================

output "cloudwatch_log_group_name" {
  description = "Name of the CloudWatch log group for Glue jobs"
  value       = aws_cloudwatch_log_group.glue_jobs.name
}

output "cloudwatch_log_group_arn" {
  description = "ARN of the CloudWatch log group for Glue jobs"
  value       = aws_cloudwatch_log_group.glue_jobs.arn
}

output "cloudwatch_alarm_names" {
  description = "Map of CloudWatch alarm names for Glue job monitoring"
  value = {
    glue_job_failures    = aws_cloudwatch_metric_alarm.glue_job_failures.alarm_name
    data_quality_issues  = aws_cloudwatch_metric_alarm.data_quality_issues.alarm_name
  }
}

# ============================================================================
# CONFIGURATION OUTPUTS
# ============================================================================

output "glue_version" {
  description = "AWS Glue version used for all jobs"
  value       = aws_glue_job.claims_processing.glue_version
}

output "worker_configuration" {
  description = "Worker configuration for Glue jobs"
  value = {
    worker_type       = var.glue_worker_type
    number_of_workers = var.glue_number_of_workers
    timeout_minutes   = var.glue_job_timeout
    max_retries       = var.glue_max_retries
  }
}

output "security_configuration" {
  description = "Security configuration details for compliance reporting"
  value = {
    name                = aws_glue_security_configuration.healthcare_security.name
    kms_key_arn        = var.kms_key_arn
    encryption_enabled = true
    compliance_level   = "HIPAA"
  }
}

# ============================================================================
# DATA CATALOG TABLE OUTPUTS
# ============================================================================

output "expected_table_names" {
  description = "Expected table names in the Glue Data Catalog after crawler execution"
  value = {
    claims_raw        = "claims_raw"
    claims_processed  = "claims_processed"
    patients_raw      = "patients_raw"
    patient_analytics = "patient_analytics"
  }
}

output "data_catalog_metadata" {
  description = "Data catalog metadata for healthcare compliance"
  value = {
    database_name         = aws_glue_catalog_database.healthcare_analytics.name
    data_classification   = "PHI"
    compliance_framework  = "HIPAA"
    retention_policy      = "7-years"
    environment          = var.environment
  }
}

# ============================================================================
# S3 PATHS OUTPUTS
# ============================================================================

output "s3_data_paths" {
  description = "S3 paths for data storage and processing"
  value = {
    raw_claims_path      = "s3://${var.data_bucket_name}/raw/claims/"
    processed_claims_path = "s3://${var.data_bucket_name}/processed/claims/"
    raw_patients_path    = "s3://${var.data_bucket_name}/raw/patients/"
    analytics_path       = "s3://${var.data_bucket_name}/analytics/"
    scripts_path         = "s3://${var.scripts_bucket_name}/"
    temp_path           = "s3://${var.temp_bucket_name}/glue-temp/"
    logs_path           = "s3://${var.logs_bucket_name}/spark-logs/"
  }
}

# ============================================================================
# JOB EXECUTION PARAMETERS
# ============================================================================

output "job_default_arguments" {
  description = "Default arguments used across Glue jobs for consistency"
  value = {
    job_language                     = "python"
    job_bookmark_option             = "job-bookmark-enable"
    enable_metrics                  = true
    enable_continuous_cloudwatch_log = true
    enable_spark_ui                 = true
    temp_dir                        = "s3://${var.temp_bucket_name}/glue-temp/"
    enable_glue_datacatalog         = true
    additional_python_modules       = join(",", var.additional_python_modules)
  }
}

# ============================================================================
# HEALTHCARE-SPECIFIC OUTPUTS
# ============================================================================

output "healthcare_compliance_settings" {
  description = "Healthcare compliance settings for audit and reporting"
  value = {
    phi_detection_enabled   = var.enable_phi_detection
    hipaa_validation_enabled = var.enable_hipaa_validation
    phi_masking_strategy    = var.phi_masking_strategy
    data_quality_threshold  = var.data_quality_threshold
    encryption_at_rest      = true
    encryption_in_transit   = true
    audit_logging_enabled   = true
  }
}

output "data_lineage_metadata" {
  description = "Data lineage metadata for governance and compliance"
  value = {
    source_tables = [
      "claims_raw",
      "patients_raw"
    ]
    processed_tables = [
      "claims_processed",
      "patient_analytics"
    ]
    transformation_jobs = [
      aws_glue_job.claims_processing.name,
      aws_glue_job.patient_analytics.name
    ]
    quality_monitoring = aws_glue_job.data_quality_monitor.name
  }
}

# ============================================================================
# COST OPTIMIZATION OUTPUTS
# ============================================================================

output "cost_optimization_settings" {
  description = "Cost optimization settings for different environments"
  value = {
    environment             = var.environment
    execution_class         = var.environment == "prod" ? "STANDARD" : "FLEX"
    auto_scaling_enabled    = var.auto_scaling_enabled
    max_concurrent_runs     = var.max_concurrent_runs
    job_bookmarks_enabled   = var.enable_job_bookmarks
    worker_type             = var.glue_worker_type
    number_of_workers       = var.glue_number_of_workers
  }
}

# ============================================================================
# OPERATIONAL OUTPUTS
# ============================================================================

output "operational_endpoints" {
  description = "Operational endpoints for monitoring and management"
  value = {
    glue_console_url = "https://${var.aws_region}.console.aws.amazon.com/glue/home?region=${var.aws_region}#catalog:tab=databases"
    cloudwatch_logs_url = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#logsV2:log-groups/log-group/${replace(aws_cloudwatch_log_group.glue_jobs.name, "/", "$252F")}"
    workflow_monitoring_url = var.enable_glue_workflows ? "https://${var.aws_region}.console.aws.amazon.com/glue/home?region=${var.aws_region}#etl:tab=workflows" : ""
  }
}

# ============================================================================
# INTEGRATION OUTPUTS FOR OTHER MODULES
# ============================================================================

output "athena_integration" {
  description = "Information for Athena module integration"
  value = {
    database_name    = aws_glue_catalog_database.healthcare_analytics.name
    table_locations = {
      claims_processed  = "s3://${var.data_bucket_name}/processed/claims/"
      patient_analytics = "s3://${var.data_bucket_name}/analytics/patients/"
    }
    partition_projection_enabled = var.partition_projection_enabled
    storage_format = var.table_storage_format
    compression_type = var.table_compression_type
  }
}