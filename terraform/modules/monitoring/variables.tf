# Healthcare Analytics Monitoring Module Variables
# Defines input variables for comprehensive monitoring, alerting, and compliance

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
  description = "Common tags to apply to all monitoring resources for governance"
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
  description = "AWS region for monitoring resources"
  type        = string
  default     = "us-east-1"
}

# ============================================================================
# ENCRYPTION AND SECURITY
# ============================================================================

variable "kms_key_arn" {
  description = "ARN of the KMS key for log encryption (HIPAA compliance)"
  type        = string
}

# ============================================================================
# S3 BUCKET ARNS (for CloudTrail data events)
# ============================================================================

variable "data_bucket_arn" {
  description = "ARN of the healthcare data S3 bucket for audit logging"
  type        = string
}

variable "logs_bucket_arn" {
  description = "ARN of the logs S3 bucket for audit logging"
  type        = string
}

# ============================================================================
# DATABASE MONITORING
# ============================================================================

variable "db_instance_identifier" {
  description = "RDS database instance identifier for monitoring"
  type        = string
}

variable "enable_database_monitoring" {
  description = "Enable detailed database performance monitoring"
  type        = bool
  default     = true
}

variable "database_cpu_threshold" {
  description = "CPU utilization threshold for database alarms (percentage)"
  type        = number
  default     = 80

  validation {
    condition     = var.database_cpu_threshold >= 50 && var.database_cpu_threshold <= 95
    error_message = "Database CPU threshold must be between 50 and 95 percent."
  }
}

variable "database_connection_threshold" {
  description = "Minimum database connections threshold for health alarm"
  type        = number
  default     = 1

  validation {
    condition     = var.database_connection_threshold >= 1
    error_message = "Database connection threshold must be at least 1."
  }
}

# ============================================================================
# LOG RETENTION AND LIFECYCLE
# ============================================================================

variable "log_retention_days" {
  description = "Number of days to retain CloudWatch logs (non-production environments)"
  type        = number
  default     = 90

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1827, 3653], var.log_retention_days)
    error_message = "Log retention days must be a valid CloudWatch Logs retention period."
  }
}

variable "security_log_retention_days" {
  description = "Number of days to retain security audit logs (always 7 years for HIPAA)"
  type        = number
  default     = 2555 # 7 years

  validation {
    condition     = var.security_log_retention_days >= 2555
    error_message = "Security logs must be retained for at least 7 years (2555 days) for HIPAA compliance."
  }
}

# ============================================================================
# CLOUDTRAIL CONFIGURATION
# ============================================================================

variable "enable_multi_region_trail" {
  description = "Enable multi-region CloudTrail for comprehensive audit coverage"
  type        = bool
  default     = true
}

variable "enable_advanced_event_selectors" {
  description = "Enable advanced event selectors for detailed healthcare data tracking"
  type        = bool
  default     = true
}

variable "force_destroy_buckets" {
  description = "Allow Terraform to destroy S3 buckets with content (dev/test only)"
  type        = bool
  default     = false
}

# ============================================================================
# HEALTHCARE-SPECIFIC MONITORING
# ============================================================================

variable "phi_access_threshold" {
  description = "Threshold for PHI access anomaly detection (access count per hour)"
  type        = number
  default     = 100

  validation {
    condition     = var.phi_access_threshold >= 10
    error_message = "PHI access threshold must be at least 10 per hour."
  }
}

variable "enable_hipaa_compliance_monitoring" {
  description = "Enable HIPAA-specific compliance monitoring and alerts"
  type        = bool
  default     = true
}

variable "enable_phi_access_tracking" {
  description = "Enable detailed PHI access tracking and anomaly detection"
  type        = bool
  default     = true
}

# ============================================================================
# SECURITY MONITORING
# ============================================================================

variable "failed_login_threshold" {
  description = "Threshold for failed login attempts alarm"
  type        = number
  default     = 10

  validation {
    condition     = var.failed_login_threshold >= 5
    error_message = "Failed login threshold must be at least 5 attempts."
  }
}

variable "enable_security_monitoring" {
  description = "Enable comprehensive security monitoring and incident detection"
  type        = bool
  default     = true
}

variable "security_alert_severity" {
  description = "Severity level for security alerts (low, medium, high, critical)"
  type        = string
  default     = "high"

  validation {
    condition     = contains(["low", "medium", "high", "critical"], var.security_alert_severity)
    error_message = "Security alert severity must be one of: low, medium, high, critical."
  }
}

# ============================================================================
# DATA QUALITY MONITORING
# ============================================================================

variable "data_quality_threshold" {
  description = "Minimum data quality score threshold (0.0 to 1.0)"
  type        = number
  default     = 0.95

  validation {
    condition     = var.data_quality_threshold >= 0.5 && var.data_quality_threshold <= 1.0
    error_message = "Data quality threshold must be between 0.5 and 1.0."
  }
}

variable "enable_data_quality_monitoring" {
  description = "Enable automated data quality monitoring and alerts"
  type        = bool
  default     = true
}

# ============================================================================
# ALERTING CONFIGURATION
# ============================================================================

variable "enable_sns_alerts" {
  description = "Enable SNS topic for alert notifications"
  type        = bool
  default     = true
}

variable "alert_email_endpoints" {
  description = "List of email addresses for alert notifications"
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for email in var.alert_email_endpoints : can(regex("^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}$", email))
    ])
    error_message = "All email addresses must be valid email format."
  }
}

variable "alert_slack_webhook_url" {
  description = "Slack webhook URL for alert notifications (optional)"
  type        = string
  default     = ""
  sensitive   = true
}

variable "alert_pagerduty_endpoint" {
  description = "PagerDuty integration endpoint for critical alerts (optional)"
  type        = string
  default     = ""
  sensitive   = true
}

# ============================================================================
# DASHBOARD CONFIGURATION
# ============================================================================

variable "enable_executive_dashboard" {
  description = "Create executive-level CloudWatch dashboard"
  type        = bool
  default     = true
}

variable "enable_operational_dashboard" {
  description = "Create operational-level CloudWatch dashboard"
  type        = bool
  default     = true
}

variable "dashboard_time_range" {
  description = "Default time range for dashboard widgets (hours)"
  type        = number
  default     = 24

  validation {
    condition     = var.dashboard_time_range >= 1 && var.dashboard_time_range <= 168
    error_message = "Dashboard time range must be between 1 and 168 hours (1 week)."
  }
}

# ============================================================================
# PERFORMANCE MONITORING
# ============================================================================

variable "enable_application_insights" {
  description = "Enable AWS Application Insights for automated monitoring"
  type        = bool
  default     = false
}

variable "custom_metrics_namespace" {
  description = "Custom CloudWatch metrics namespace for healthcare analytics"
  type        = string
  default     = "Healthcare/Analytics"
}

variable "enable_x_ray_tracing" {
  description = "Enable AWS X-Ray distributed tracing"
  type        = bool
  default     = false
}

# ============================================================================
# COST MONITORING
# ============================================================================

variable "enable_cost_monitoring" {
  description = "Enable cost monitoring and budget alerts"
  type        = bool
  default     = true
}

variable "monthly_budget_limit" {
  description = "Monthly budget limit in USD for cost alerts (0 = no limit)"
  type        = number
  default     = 1000

  validation {
    condition     = var.monthly_budget_limit >= 0
    error_message = "Monthly budget limit must be non-negative."
  }
}

variable "cost_alert_threshold_percentage" {
  description = "Percentage of budget that triggers cost alert"
  type        = number
  default     = 80

  validation {
    condition     = var.cost_alert_threshold_percentage >= 50 && var.cost_alert_threshold_percentage <= 100
    error_message = "Cost alert threshold must be between 50 and 100 percent."
  }
}

# ============================================================================
# COMPLIANCE AND AUDIT
# ============================================================================

variable "enable_config_rules" {
  description = "Enable AWS Config rules for compliance monitoring"
  type        = bool
  default     = true
}

variable "enable_guardduty_integration" {
  description = "Enable AWS GuardDuty integration for threat detection"
  type        = bool
  default     = true
}

variable "enable_inspector_integration" {
  description = "Enable AWS Inspector integration for vulnerability assessment"
  type        = bool
  default     = false
}

variable "compliance_report_frequency" {
  description = "Frequency for automated compliance reports (daily, weekly, monthly)"
  type        = string
  default     = "weekly"

  validation {
    condition     = contains(["daily", "weekly", "monthly"], var.compliance_report_frequency)
    error_message = "Compliance report frequency must be daily, weekly, or monthly."
  }
}

# ============================================================================
# ENVIRONMENT-SPECIFIC OVERRIDES
# ============================================================================

variable "environment_specific_settings" {
  description = "Environment-specific monitoring configuration overrides"
  type = map(object({
    log_retention_days          = optional(number)
    enable_detailed_monitoring  = optional(bool)
    alert_threshold_multiplier  = optional(number)
    dashboard_refresh_interval  = optional(number)
  }))
  default = {}
}

# ============================================================================
# INTEGRATION SETTINGS
# ============================================================================

variable "external_monitoring_tools" {
  description = "External monitoring tools integration configuration"
  type = map(object({
    enabled    = bool
    endpoint   = string
    auth_token = string
  }))
  default   = {}
  sensitive = true
}

variable "enable_prometheus_export" {
  description = "Enable Prometheus metrics export for external monitoring"
  type        = bool
  default     = false
}

variable "enable_grafana_integration" {
  description = "Enable Grafana integration for advanced visualization"
  type        = bool
  default     = false
}