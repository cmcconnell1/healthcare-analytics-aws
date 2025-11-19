# Healthcare Analytics Monitoring Module Outputs
# Provides monitoring resource identifiers and configuration for integration

# ============================================================================
# CLOUDWATCH LOG GROUPS OUTPUTS
# ============================================================================

output "log_group_names" {
  description = "Map of all CloudWatch log group names for application integration"
  value = {
    application     = aws_cloudwatch_log_group.application_logs.name
    database        = aws_cloudwatch_log_group.database_logs.name
    security_audit  = aws_cloudwatch_log_group.security_audit_logs.name
    etl             = aws_cloudwatch_log_group.etl_logs.name
    api             = aws_cloudwatch_log_group.api_logs.name
  }
}

output "log_group_arns" {
  description = "Map of all CloudWatch log group ARNs for IAM policies"
  value = {
    application     = aws_cloudwatch_log_group.application_logs.arn
    database        = aws_cloudwatch_log_group.database_logs.arn
    security_audit  = aws_cloudwatch_log_group.security_audit_logs.arn
    etl             = aws_cloudwatch_log_group.etl_logs.arn
    api             = aws_cloudwatch_log_group.api_logs.arn
  }
}

output "application_log_group_name" {
  description = "Name of the application log group for healthcare analytics"
  value       = aws_cloudwatch_log_group.application_logs.name
}

output "security_audit_log_group_name" {
  description = "Name of the security audit log group for HIPAA compliance"
  value       = aws_cloudwatch_log_group.security_audit_logs.name
}

# ============================================================================
# CLOUDTRAIL OUTPUTS
# ============================================================================

output "cloudtrail_name" {
  description = "Name of the CloudTrail for healthcare audit compliance"
  value       = aws_cloudtrail.healthcare_audit_trail.name
}

output "cloudtrail_arn" {
  description = "ARN of the CloudTrail for healthcare audit compliance"
  value       = aws_cloudtrail.healthcare_audit_trail.arn
}

output "cloudtrail_s3_bucket_name" {
  description = "Name of the S3 bucket storing CloudTrail logs"
  value       = aws_s3_bucket.cloudtrail_logs.id
}

output "cloudtrail_s3_bucket_arn" {
  description = "ARN of the S3 bucket storing CloudTrail logs"
  value       = aws_s3_bucket.cloudtrail_logs.arn
}

# ============================================================================
# SNS ALERTING OUTPUTS
# ============================================================================

output "sns_topic_arn" {
  description = "ARN of the SNS topic for healthcare platform alerts"
  value       = aws_sns_topic.healthcare_alerts.arn
}

output "sns_topic_name" {
  description = "Name of the SNS topic for healthcare platform alerts"
  value       = aws_sns_topic.healthcare_alerts.name
}

# ============================================================================
# CLOUDWATCH ALARMS OUTPUTS
# ============================================================================

output "alarm_names" {
  description = "Map of all CloudWatch alarm names for monitoring dashboard"
  value = {
    database_connection_health = aws_cloudwatch_metric_alarm.database_connection_health.alarm_name
    high_cpu_utilization      = aws_cloudwatch_metric_alarm.high_cpu_utilization.alarm_name
    failed_login_attempts      = aws_cloudwatch_metric_alarm.failed_login_attempts.alarm_name
    phi_access_anomaly         = aws_cloudwatch_metric_alarm.phi_access_anomaly.alarm_name
    data_quality_degradation   = aws_cloudwatch_metric_alarm.data_quality_degradation.alarm_name
  }
}

output "alarm_arns" {
  description = "Map of all CloudWatch alarm ARNs for automation and integration"
  value = {
    database_connection_health = aws_cloudwatch_metric_alarm.database_connection_health.arn
    high_cpu_utilization      = aws_cloudwatch_metric_alarm.high_cpu_utilization.arn
    failed_login_attempts      = aws_cloudwatch_metric_alarm.failed_login_attempts.arn
    phi_access_anomaly         = aws_cloudwatch_metric_alarm.phi_access_anomaly.arn
    data_quality_degradation   = aws_cloudwatch_metric_alarm.data_quality_degradation.arn
  }
}

output "critical_alarms" {
  description = "List of critical alarm names for priority monitoring"
  value = [
    aws_cloudwatch_metric_alarm.database_connection_health.alarm_name,
    aws_cloudwatch_metric_alarm.failed_login_attempts.alarm_name,
    aws_cloudwatch_metric_alarm.phi_access_anomaly.alarm_name
  ]
}

# ============================================================================
# DASHBOARD OUTPUTS
# ============================================================================

output "dashboard_name" {
  description = "Name of the executive CloudWatch dashboard"
  value       = aws_cloudwatch_dashboard.healthcare_executive_dashboard.dashboard_name
}

output "dashboard_url" {
  description = "URL to access the executive CloudWatch dashboard"
  value       = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#dashboards:name=${aws_cloudwatch_dashboard.healthcare_executive_dashboard.dashboard_name}"
}

# ============================================================================
# CLOUDWATCH INSIGHTS QUERIES OUTPUTS
# ============================================================================

output "log_insights_queries" {
  description = "Map of CloudWatch Insights query names for healthcare analytics"
  value = {
    phi_access_analysis = aws_cloudwatch_query_definition.phi_access_analysis.name
    database_slow_queries = aws_cloudwatch_query_definition.database_slow_queries.name
    security_incidents = aws_cloudwatch_query_definition.security_incidents.name
  }
}

output "log_insights_query_ids" {
  description = "Map of CloudWatch Insights query IDs for programmatic access"
  value = {
    phi_access_analysis = aws_cloudwatch_query_definition.phi_access_analysis.query_definition_id
    database_slow_queries = aws_cloudwatch_query_definition.database_slow_queries.query_definition_id
    security_incidents = aws_cloudwatch_query_definition.security_incidents.query_definition_id
  }
}

# ============================================================================
# SECURITY AND COMPLIANCE OUTPUTS
# ============================================================================

output "audit_trail_configuration" {
  description = "Audit trail configuration for HIPAA compliance reporting"
  value = {
    trail_name                    = aws_cloudtrail.healthcare_audit_trail.name
    trail_arn                     = aws_cloudtrail.healthcare_audit_trail.arn
    multi_region_enabled          = var.enable_multi_region_trail
    log_file_validation_enabled   = aws_cloudtrail.healthcare_audit_trail.enable_log_file_validation
    kms_encryption_enabled        = true
    kms_key_arn                   = var.kms_key_arn
    cloudwatch_logs_enabled       = true
    cloudwatch_log_group_arn      = aws_cloudwatch_log_group.security_audit_logs.arn
  }
}

output "hipaa_compliance_features" {
  description = "HIPAA compliance features enabled in monitoring"
  value = {
    audit_logging_enabled         = true
    encryption_at_rest           = true
    log_retention_7_years        = var.security_log_retention_days >= 2555
    phi_access_monitoring        = var.enable_phi_access_tracking
    security_incident_detection  = var.enable_security_monitoring
    data_quality_monitoring      = var.enable_data_quality_monitoring
  }
}

output "security_monitoring_features" {
  description = "Security monitoring features for threat detection"
  value = {
    failed_login_monitoring      = true
    phi_access_anomaly_detection = var.enable_phi_access_tracking
    cloudtrail_monitoring        = true
    security_audit_logging       = true
    real_time_alerting          = true
    automated_incident_response  = false  # Future enhancement
  }
}

# ============================================================================
# MONITORING THRESHOLDS OUTPUTS
# ============================================================================

output "monitoring_thresholds" {
  description = "Configured monitoring thresholds for alert tuning"
  value = {
    database_cpu_threshold         = var.database_cpu_threshold
    database_connection_threshold  = var.database_connection_threshold
    failed_login_threshold         = var.failed_login_threshold
    phi_access_threshold          = var.phi_access_threshold
    data_quality_threshold        = var.data_quality_threshold
  }
}

# ============================================================================
# OPERATIONAL OUTPUTS
# ============================================================================

output "operational_endpoints" {
  description = "Operational endpoints for monitoring and management"
  value = {
    cloudwatch_console_url = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}"
    cloudtrail_console_url = "https://${var.aws_region}.console.aws.amazon.com/cloudtrail/home?region=${var.aws_region}"
    logs_insights_url      = "https://${var.aws_region}.console.aws.amazon.com/cloudwatch/home?region=${var.aws_region}#logsV2:logs-insights"
    sns_console_url        = "https://${var.aws_region}.console.aws.amazon.com/sns/v3/home?region=${var.aws_region}"
  }
}

# ============================================================================
# INTEGRATION OUTPUTS
# ============================================================================

output "log_streaming_configuration" {
  description = "Configuration for log streaming to external systems"
  value = {
    kinesis_data_firehose_compatible = true
    elasticsearch_compatible         = true
    splunk_compatible               = true
    log_format                      = "JSON"
    encryption_required             = true
  }
}

output "metrics_export_configuration" {
  description = "Configuration for metrics export to external monitoring"
  value = {
    prometheus_export_enabled = var.enable_prometheus_export
    grafana_integration      = var.enable_grafana_integration
    custom_metrics_namespace = var.custom_metrics_namespace
    cloudwatch_api_access    = true
  }
}

# ============================================================================
# COST MONITORING OUTPUTS
# ============================================================================

output "cost_monitoring_configuration" {
  description = "Cost monitoring and budget configuration"
  value = {
    cost_monitoring_enabled   = var.enable_cost_monitoring
    monthly_budget_limit     = var.monthly_budget_limit
    cost_alert_threshold     = var.cost_alert_threshold_percentage
    log_retention_cost_impact = {
      security_logs_retention_days = var.security_log_retention_days
      application_logs_retention_days = local.log_retention_days
      estimated_monthly_log_cost = "Variable based on log volume"
    }
  }
}

# ============================================================================
# HEALTHCARE-SPECIFIC OUTPUTS
# ============================================================================

output "healthcare_monitoring_features" {
  description = "Healthcare-specific monitoring capabilities"
  value = {
    phi_access_tracking        = var.enable_phi_access_tracking
    hipaa_compliance_monitoring = var.enable_hipaa_compliance_monitoring
    data_quality_monitoring    = var.enable_data_quality_monitoring
    audit_trail_completeness   = true
    encryption_monitoring      = true
    access_pattern_analysis    = true
    clinical_data_validation   = true
  }
}

output "compliance_reporting_configuration" {
  description = "Configuration for automated compliance reporting"
  value = {
    report_frequency           = var.compliance_report_frequency
    audit_log_location        = aws_s3_bucket.cloudtrail_logs.id
    security_metrics_namespace = "Healthcare/Security"
    compliance_metrics_namespace = "Healthcare/Compliance"
    automated_reports_enabled = true
  }
}

# ============================================================================
# TROUBLESHOOTING OUTPUTS
# ============================================================================

output "troubleshooting_resources" {
  description = "Resources for troubleshooting and incident response"
  value = {
    log_groups_for_debugging = {
      application_errors    = aws_cloudwatch_log_group.application_logs.name
      database_performance = aws_cloudwatch_log_group.database_logs.name
      security_incidents   = aws_cloudwatch_log_group.security_audit_logs.name
      etl_job_failures     = aws_cloudwatch_log_group.etl_logs.name
    }

    pre_built_queries = {
      phi_access_analysis   = aws_cloudwatch_query_definition.phi_access_analysis.name
      slow_query_analysis   = aws_cloudwatch_query_definition.database_slow_queries.name
      security_investigation = aws_cloudwatch_query_definition.security_incidents.name
    }

    dashboard_for_ops = aws_cloudwatch_dashboard.healthcare_executive_dashboard.dashboard_name

    alert_channel = aws_sns_topic.healthcare_alerts.arn
  }
}

# ============================================================================
# CONFIGURATION SUMMARY
# ============================================================================

output "monitoring_configuration_summary" {
  description = "Complete monitoring configuration summary for documentation"
  value = {
    environment = var.environment

    log_retention = {
      application_logs = "${local.log_retention_days} days"
      security_logs   = "${var.security_log_retention_days} days (HIPAA compliance)"
      database_logs   = "${local.log_retention_days} days"
    }

    encryption = {
      logs_encrypted     = true
      cloudtrail_encrypted = true
      kms_key_arn       = var.kms_key_arn
    }

    alerting = {
      sns_topic_configured = true
      critical_alarms_count = 5
      security_monitoring  = var.enable_security_monitoring
    }

    compliance = {
      hipaa_features_enabled = var.enable_hipaa_compliance_monitoring
      audit_trail_enabled   = true
      phi_monitoring_enabled = var.enable_phi_access_tracking
    }

    dashboards = {
      executive_dashboard_created = true
      log_insights_queries_count = 3
    }
  }
}