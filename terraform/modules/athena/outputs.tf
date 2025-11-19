# Healthcare Analytics Athena Module Outputs
# Provides Athena resource identifiers and configuration for use by other modules

# ============================================================================
# ATHENA WORKGROUP OUTPUTS
# ============================================================================

output "primary_workgroup_name" {
  description = "Name of the primary Athena workgroup for healthcare analytics"
  value       = aws_athena_workgroup.healthcare_analytics.name
}

output "primary_workgroup_arn" {
  description = "ARN of the primary Athena workgroup"
  value       = aws_athena_workgroup.healthcare_analytics.arn
}

output "development_workgroup_name" {
  description = "Name of the development Athena workgroup"
  value       = var.create_development_workgroup ? aws_athena_workgroup.development[0].name : ""
}

output "development_workgroup_arn" {
  description = "ARN of the development Athena workgroup"
  value       = var.create_development_workgroup ? aws_athena_workgroup.development[0].arn : ""
}

output "workgroup_names" {
  description = "Map of all Athena workgroup names"
  value = {
    primary     = aws_athena_workgroup.healthcare_analytics.name
    development = var.create_development_workgroup ? aws_athena_workgroup.development[0].name : ""
  }
}

# ============================================================================
# ATHENA DATA CATALOG OUTPUTS
# ============================================================================

output "data_catalog_name" {
  description = "Name of the Athena data catalog"
  value       = aws_athena_data_catalog.glue_catalog.name
}

output "data_catalog_type" {
  description = "Type of the Athena data catalog"
  value       = aws_athena_data_catalog.glue_catalog.type
}

output "glue_database_name" {
  description = "Name of the Glue database used by Athena"
  value       = var.glue_database_name
}

# ============================================================================
# NAMED QUERIES OUTPUTS
# ============================================================================

output "named_query_names" {
  description = "Map of all named query names for reference"
  value = var.enable_named_queries ? {
    claims_fraud_analysis       = aws_athena_named_query.claims_fraud_analysis.name
    patient_risk_stratification = aws_athena_named_query.patient_risk_stratification.name
    cost_analysis_dashboard     = aws_athena_named_query.cost_analysis_dashboard.name
    provider_performance_analysis = aws_athena_named_query.provider_performance_analysis.name
  } : {}
}

output "named_query_ids" {
  description = "Map of all named query IDs for programmatic access"
  value = var.enable_named_queries ? {
    claims_fraud_analysis       = aws_athena_named_query.claims_fraud_analysis.id
    patient_risk_stratification = aws_athena_named_query.patient_risk_stratification.id
    cost_analysis_dashboard     = aws_athena_named_query.cost_analysis_dashboard.id
    provider_performance_analysis = aws_athena_named_query.provider_performance_analysis.id
  } : {}
}

# ============================================================================
# QUERY CONFIGURATION OUTPUTS
# ============================================================================

output "query_result_location" {
  description = "S3 location for Athena query results"
  value       = "s3://${var.athena_results_bucket_name}/queries/"
}

output "query_result_encryption" {
  description = "Encryption configuration for query results"
  value = {
    encryption_type = "SSE-KMS"
    kms_key_arn    = var.kms_key_arn
  }
}

output "athena_engine_version" {
  description = "Athena engine version being used"
  value       = var.athena_engine_version
}

# ============================================================================
# MONITORING OUTPUTS
# ============================================================================

output "cloudwatch_dashboard_name" {
  description = "Name of the CloudWatch dashboard for Athena monitoring"
  value       = var.enable_cloudwatch_dashboard ? aws_cloudwatch_dashboard.athena_monitoring[0].dashboard_name : ""
}

output "cloudwatch_alarm_names" {
  description = "Map of CloudWatch alarm names for Athena monitoring"
  value = {
    high_data_scan_cost = var.enable_cost_monitoring ? aws_cloudwatch_metric_alarm.high_data_scan_cost[0].alarm_name : ""
    query_failures      = var.enable_failure_monitoring ? aws_cloudwatch_metric_alarm.query_failures[0].alarm_name : ""
  }
}

output "monitoring_configuration" {
  description = "Monitoring configuration for Athena resources"
  value = {
    cloudwatch_metrics_enabled = var.enable_cloudwatch_metrics
    cost_monitoring_enabled     = var.enable_cost_monitoring
    failure_monitoring_enabled  = var.enable_failure_monitoring
    dashboard_enabled          = var.enable_cloudwatch_dashboard
    sns_topic_arn             = var.sns_topic_arn
  }
}

# ============================================================================
# SECURITY AND COMPLIANCE OUTPUTS
# ============================================================================

output "security_configuration" {
  description = "Security configuration for healthcare compliance"
  value = {
    encryption_enabled           = true
    kms_key_arn                 = var.kms_key_arn
    enforce_workgroup_config     = true
    phi_query_logging_enabled    = var.enable_phi_query_logging
    hipaa_compliance_enabled     = var.enable_hipaa_compliance_checks
    audit_trail_enabled         = var.audit_trail_enabled
  }
}

output "hipaa_compliance_features" {
  description = "HIPAA compliance features enabled for Athena"
  value = {
    encryption_at_rest    = true
    encryption_in_transit = true
    query_logging        = var.enable_phi_query_logging
    audit_trail          = var.audit_trail_enabled
    access_controls      = var.enable_fine_grained_access_control
    data_masking         = var.data_masking_enabled
  }
}

# ============================================================================
# COST CONTROL OUTPUTS
# ============================================================================

output "cost_control_settings" {
  description = "Cost control settings for Athena workgroups"
  value = {
    workgroup_cost_controls_enabled = var.enable_workgroup_cost_controls
    monthly_cost_limit             = var.monthly_query_cost_limit
    dev_bytes_scanned_cutoff       = var.dev_bytes_scanned_cutoff
    data_scan_alarm_threshold      = var.data_scan_alarm_threshold
    query_result_lifecycle_days    = var.query_result_lifecycle_days
  }
}

# ============================================================================
# INTEGRATION OUTPUTS
# ============================================================================

output "integration_endpoints" {
  description = "Integration endpoints for external tools"
  value = {
    athena_api_endpoint = "https://athena.${var.aws_region}.amazonaws.com"
    jdbc_connection_string = "jdbc:awsathena://athena.${var.aws_region}.amazonaws.com:443;S3OutputLocation=s3://${var.athena_results_bucket_name}/queries/;Workgroup=${aws_athena_workgroup.healthcare_analytics.name}"
    odbc_connection_string = "Driver=Amazon Athena ODBC Driver;AwsRegion=${var.aws_region};AuthenticationType=IAM Credentials;S3OutputLocation=s3://${var.athena_results_bucket_name}/queries/;Workgroup=${aws_athena_workgroup.healthcare_analytics.name}"
  }
}

output "bi_tool_integrations" {
  description = "Business Intelligence tool integration status"
  value = {
    quicksight_enabled = var.quicksight_integration_enabled
    tableau_enabled    = var.tableau_integration_enabled
    power_bi_enabled   = var.power_bi_integration_enabled
  }
}

# ============================================================================
# OPERATIONAL OUTPUTS
# ============================================================================

output "operational_endpoints" {
  description = "Operational endpoints for management and monitoring"
  value = {
    athena_console_url = "https://${var.aws_region}.console.aws.amazon.com/athena/home?region=${var.aws_region}#query"
    workgroup_console_url = "https://${var.aws_region}.console.aws.amazon.com/athena/home?region=${var.aws_region}#workgroups"
    cloudwatch_dashboard_url = var.enable_cloudwatch_dashboard ? "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards:name=${aws_cloudwatch_dashboard.athena_monitoring[0].dashboard_name}" : ""
  }
}

# ============================================================================
# QUERY OPTIMIZATION OUTPUTS
# ============================================================================

output "performance_optimization" {
  description = "Performance optimization settings for Athena queries"
  value = {
    partition_projection_enabled      = var.enable_partition_projection
    columnar_storage_optimization     = var.enable_columnar_storage_optimization
    result_caching_enabled           = var.enable_result_caching
    max_concurrent_queries           = var.max_concurrent_queries
    query_execution_timeout_minutes  = var.query_execution_timeout
  }
}

# ============================================================================
# HEALTHCARE ANALYTICS OUTPUTS
# ============================================================================

output "healthcare_analytics_queries" {
  description = "Available healthcare analytics query templates"
  value = var.enable_named_queries ? {
    fraud_detection = {
      name        = aws_athena_named_query.claims_fraud_analysis.name
      description = "Identify potential fraudulent claims based on patterns"
      use_case    = "Claims fraud detection and provider monitoring"
    }
    risk_stratification = {
      name        = aws_athena_named_query.patient_risk_stratification.name
      description = "Stratify patients by risk level for care management"
      use_case    = "Population health management and care coordination"
    }
    cost_analysis = {
      name        = aws_athena_named_query.cost_analysis_dashboard.name
      description = "Healthcare cost analysis for executive reporting"
      use_case    = "Financial reporting and cost optimization"
    }
    provider_performance = {
      name        = aws_athena_named_query.provider_performance_analysis.name
      description = "Provider performance metrics for network optimization"
      use_case    = "Provider network management and quality assessment"
    }
  } : {}
}

# ============================================================================
# DATA GOVERNANCE OUTPUTS
# ============================================================================

output "data_governance_metadata" {
  description = "Data governance metadata for compliance reporting"
  value = {
    database_name         = var.glue_database_name
    data_classification   = "PHI"
    compliance_framework  = "HIPAA"
    encryption_standard   = "AES-256-KMS"
    retention_policy      = "${var.phi_data_retention_days} days"
    access_control_level  = "Fine-grained"
    audit_logging        = "Enabled"
    environment          = var.environment
  }
}

# ============================================================================
# CONFIGURATION SUMMARY
# ============================================================================

output "athena_configuration_summary" {
  description = "Complete Athena configuration summary for documentation"
  value = {
    # Workgroups
    primary_workgroup    = aws_athena_workgroup.healthcare_analytics.name
    development_workgroup = var.create_development_workgroup ? aws_athena_workgroup.development[0].name : "Not Created"

    # Security
    encryption_enabled   = true
    kms_key_arn         = var.kms_key_arn

    # Monitoring
    cloudwatch_enabled   = var.enable_cloudwatch_metrics
    alarms_configured   = var.enable_cost_monitoring || var.enable_failure_monitoring

    # Healthcare Compliance
    hipaa_compliant     = var.enable_hipaa_compliance_checks
    phi_logging_enabled = var.enable_phi_query_logging

    # Performance
    engine_version      = var.athena_engine_version
    result_caching      = var.enable_result_caching

    # Cost Controls
    cost_monitoring     = var.enable_cost_monitoring
    monthly_limit       = var.monthly_query_cost_limit > 0 ? "${var.monthly_query_cost_limit} USD" : "No limit"

    # Integration
    data_catalog_type   = "Glue"
    result_location     = "s3://${var.athena_results_bucket_name}/queries/"
  }
}