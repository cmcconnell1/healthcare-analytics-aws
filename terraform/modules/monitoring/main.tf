# Healthcare Analytics Monitoring Module
# Creates comprehensive monitoring, alerting, and observability for healthcare data platform
# Implements HIPAA-compliant logging and audit trails with security monitoring

# Local variables for consistent resource naming and configuration
locals {
  # Common tags for all monitoring resources
  common_tags = merge(var.tags, {
    Module     = "monitoring"
    Purpose    = "healthcare-observability"
    Compliance = "HIPAA"
  })

  # Resource naming convention
  resource_prefix = "${var.project_name}-${var.environment}"

  # Common log retention period based on environment
  log_retention_days = var.environment == "prod" ? 2555 : var.log_retention_days # 7 years for prod HIPAA compliance
}

# ============================================================================
# CLOUDWATCH LOG GROUPS
# Centralized logging for all healthcare analytics components
# ============================================================================

# Application logs for healthcare analytics platform
resource "aws_cloudwatch_log_group" "application_logs" {
  name              = "/healthcare-analytics/${var.environment}/application"
  retention_in_days = local.log_retention_days
  kms_key_id        = var.kms_key_arn

  tags = merge(local.common_tags, {
    LogType = "application"
  })
}

# Database audit logs for PostgreSQL
resource "aws_cloudwatch_log_group" "database_logs" {
  name              = "/healthcare-analytics/${var.environment}/database"
  retention_in_days = local.log_retention_days
  kms_key_id        = var.kms_key_arn

  tags = merge(local.common_tags, {
    LogType = "database-audit"
  })
}

# Security audit logs for HIPAA compliance
resource "aws_cloudwatch_log_group" "security_audit_logs" {
  name              = "/healthcare-analytics/${var.environment}/security-audit"
  retention_in_days = 2555 # Always 7 years for security logs
  kms_key_id        = var.kms_key_arn

  tags = merge(local.common_tags, {
    LogType     = "security-audit"
    Compliance  = "HIPAA-Required"
    Retention   = "7-years"
  })
}

# ETL job logs for data processing monitoring
resource "aws_cloudwatch_log_group" "etl_logs" {
  name              = "/healthcare-analytics/${var.environment}/etl"
  retention_in_days = local.log_retention_days
  kms_key_id        = var.kms_key_arn

  tags = merge(local.common_tags, {
    LogType = "etl-processing"
  })
}

# API access logs for healthcare data API
resource "aws_cloudwatch_log_group" "api_logs" {
  name              = "/healthcare-analytics/${var.environment}/api"
  retention_in_days = local.log_retention_days
  kms_key_id        = var.kms_key_arn

  tags = merge(local.common_tags, {
    LogType = "api-access"
  })
}

# ============================================================================
# CLOUDTRAIL FOR AUDIT COMPLIANCE
# Complete audit trail for HIPAA compliance and security monitoring
# ============================================================================

# S3 bucket for CloudTrail logs
resource "aws_s3_bucket" "cloudtrail_logs" {
  bucket        = "${local.resource_prefix}-cloudtrail-logs"
  force_destroy = var.force_destroy_buckets

  tags = local.common_tags
}

# CloudTrail bucket versioning
resource "aws_s3_bucket_versioning" "cloudtrail_versioning" {
  bucket = aws_s3_bucket.cloudtrail_logs.id
  versioning_configuration {
    status = "Enabled"
  }
}

# CloudTrail bucket encryption
resource "aws_s3_bucket_server_side_encryption_configuration" "cloudtrail_encryption" {
  bucket = aws_s3_bucket.cloudtrail_logs.id

  rule {
    apply_server_side_encryption_by_default {
      kms_master_key_id = var.kms_key_arn
      sse_algorithm     = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

# Block public access for CloudTrail bucket
resource "aws_s3_bucket_public_access_block" "cloudtrail_pab" {
  bucket = aws_s3_bucket.cloudtrail_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# CloudTrail bucket policy
data "aws_iam_policy_document" "cloudtrail_bucket_policy" {
  statement {
    sid    = "AWSCloudTrailAclCheck"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    actions   = ["s3:GetBucketAcl"]
    resources = [aws_s3_bucket.cloudtrail_logs.arn]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = ["arn:aws:cloudtrail:${var.aws_region}:${var.aws_account_id}:trail/${local.resource_prefix}-audit-trail"]
    }
  }

  statement {
    sid    = "AWSCloudTrailWrite"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudtrail.amazonaws.com"]
    }

    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.cloudtrail_logs.arn}/*"]

    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-acl"
      values   = ["bucket-owner-full-control"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:SourceArn"
      values   = ["arn:aws:cloudtrail:${var.aws_region}:${var.aws_account_id}:trail/${local.resource_prefix}-audit-trail"]
    }
  }
}

resource "aws_s3_bucket_policy" "cloudtrail_bucket_policy" {
  bucket = aws_s3_bucket.cloudtrail_logs.id
  policy = data.aws_iam_policy_document.cloudtrail_bucket_policy.json
}

# CloudTrail for comprehensive audit logging
resource "aws_cloudtrail" "healthcare_audit_trail" {
  name           = "${local.resource_prefix}-audit-trail"
  s3_bucket_name = aws_s3_bucket.cloudtrail_logs.id
  s3_key_prefix  = "healthcare-audit-logs"

  # Enable CloudTrail logging
  enable_logging                = true
  include_global_service_events = true
  is_multi_region_trail        = var.enable_multi_region_trail
  is_organization_trail        = false

  # Enable log file validation for integrity
  enable_log_file_validation = true

  # KMS encryption for log files
  kms_key_id = var.kms_key_arn

  # Send logs to CloudWatch for real-time monitoring
  cloud_watch_logs_group_arn = "${aws_cloudwatch_log_group.security_audit_logs.arn}:*"
  cloud_watch_logs_role_arn  = aws_iam_role.cloudtrail_cloudwatch_role.arn

  # Event selector for healthcare-specific resources
  event_selector {
    read_write_type                 = "All"
    include_management_events       = true
    exclude_management_event_sources = []

    # Data events for S3 buckets containing healthcare data
    data_resource {
      type   = "AWS::S3::Object"
      values = ["${var.data_bucket_arn}/*"]
    }

    # Data events for database access
    data_resource {
      type   = "AWS::S3::Object"
      values = ["${var.logs_bucket_arn}/*"]
    }
  }

  # Advanced event selectors for detailed tracking
  dynamic "advanced_event_selector" {
    for_each = var.enable_advanced_event_selectors ? [1] : []

    content {
      name = "Healthcare PHI Data Access"

      field_selector {
        field  = "eventCategory"
        equals = ["Data"]
      }

      field_selector {
        field  = "resources.type"
        equals = ["AWS::S3::Object"]
      }

      field_selector {
        field      = "resources.ARN"
        starts_with = [var.data_bucket_arn]
      }
    }
  }

  tags = merge(local.common_tags, {
    Purpose = "hipaa-audit-compliance"
  })

  depends_on = [aws_s3_bucket_policy.cloudtrail_bucket_policy]
}

# IAM role for CloudTrail CloudWatch integration
resource "aws_iam_role" "cloudtrail_cloudwatch_role" {
  name = "${local.resource_prefix}-cloudtrail-cloudwatch-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "cloudtrail.amazonaws.com"
        }
      }
    ]
  })

  tags = local.common_tags
}

# IAM policy for CloudTrail CloudWatch access
resource "aws_iam_role_policy" "cloudtrail_cloudwatch_policy" {
  name = "${local.resource_prefix}-cloudtrail-cloudwatch-policy"
  role = aws_iam_role.cloudtrail_cloudwatch_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:PutLogEvents",
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:DescribeLogStreams"
        ]
        Resource = "${aws_cloudwatch_log_group.security_audit_logs.arn}:*"
      }
    ]
  })
}

# ============================================================================
# SNS TOPIC FOR ALERTING
# Central notification system for healthcare platform alerts
# ============================================================================

resource "aws_sns_topic" "healthcare_alerts" {
  name              = "${local.resource_prefix}-healthcare-alerts"
  kms_master_key_id = var.kms_key_arn

  tags = local.common_tags
}

resource "aws_sns_topic_policy" "healthcare_alerts_policy" {
  arn = aws_sns_topic.healthcare_alerts.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowCloudWatchAlarmsToPublish"
        Effect = "Allow"
        Principal = {
          Service = "cloudwatch.amazonaws.com"
        }
        Action   = "SNS:Publish"
        Resource = aws_sns_topic.healthcare_alerts.arn
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = var.aws_account_id
          }
        }
      }
    ]
  })
}

# ============================================================================
# CLOUDWATCH ALARMS
# Comprehensive monitoring and alerting for healthcare platform
# ============================================================================

# Database connection health alarm
resource "aws_cloudwatch_metric_alarm" "database_connection_health" {
  alarm_name          = "${local.resource_prefix}-database-connection-health"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = "300"
  statistic           = "Average"
  threshold           = "1"
  alarm_description   = "This metric monitors RDS database connectivity for healthcare platform"
  alarm_actions       = [aws_sns_topic.healthcare_alerts.arn]
  ok_actions          = [aws_sns_topic.healthcare_alerts.arn]

  dimensions = {
    DBInstanceIdentifier = var.db_instance_identifier
  }

  tags = local.common_tags
}

# High CPU utilization alarm
resource "aws_cloudwatch_metric_alarm" "high_cpu_utilization" {
  alarm_name          = "${local.resource_prefix}-high-cpu-utilization"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = "300"
  statistic           = "Average"
  threshold           = "80"
  alarm_description   = "This metric monitors high CPU utilization on healthcare database"
  alarm_actions       = [aws_sns_topic.healthcare_alerts.arn]

  dimensions = {
    DBInstanceIdentifier = var.db_instance_identifier
  }

  tags = local.common_tags
}

# Failed login attempts alarm (security monitoring)
resource "aws_cloudwatch_metric_alarm" "failed_login_attempts" {
  alarm_name          = "${local.resource_prefix}-failed-login-attempts"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"
  metric_name         = "FailedLoginAttempts"
  namespace           = "Healthcare/Security"
  period              = "300"
  statistic           = "Sum"
  threshold           = "10"
  alarm_description   = "This metric monitors failed login attempts for security threats"
  alarm_actions       = [aws_sns_topic.healthcare_alerts.arn]

  treat_missing_data = "notBreaching"

  tags = merge(local.common_tags, {
    SecurityLevel = "Critical"
  })
}

# PHI access anomaly detection alarm
resource "aws_cloudwatch_metric_alarm" "phi_access_anomaly" {
  alarm_name          = "${local.resource_prefix}-phi-access-anomaly"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"
  metric_name         = "PHIAccessCount"
  namespace           = "Healthcare/Compliance"
  period              = "300"
  statistic           = "Sum"
  threshold           = var.phi_access_threshold
  alarm_description   = "This metric monitors unusual PHI access patterns for HIPAA compliance"
  alarm_actions       = [aws_sns_topic.healthcare_alerts.arn]

  treat_missing_data = "notBreaching"

  tags = merge(local.common_tags, {
    ComplianceLevel = "HIPAA-Critical"
  })
}

# Data quality degradation alarm
resource "aws_cloudwatch_metric_alarm" "data_quality_degradation" {
  alarm_name          = "${local.resource_prefix}-data-quality-degradation"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "DataQualityScore"
  namespace           = "Healthcare/DataQuality"
  period              = "3600"
  statistic           = "Average"
  threshold           = "0.95"
  alarm_description   = "This metric monitors data quality degradation in healthcare pipelines"
  alarm_actions       = [aws_sns_topic.healthcare_alerts.arn]

  treat_missing_data = "breaching"

  tags = local.common_tags
}

# ============================================================================
# CUSTOM CLOUDWATCH DASHBOARD
# Executive dashboard for healthcare analytics platform monitoring
# ============================================================================

resource "aws_cloudwatch_dashboard" "healthcare_executive_dashboard" {
  dashboard_name = "${local.resource_prefix}-executive-dashboard"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", var.db_instance_identifier],
            [".", "DatabaseConnections", ".", "."],
            [".", "ReadLatency", ".", "."],
            [".", "WriteLatency", ".", "."]
          ]
          view    = "timeSeries"
          stacked = false
          region  = var.aws_region
          title   = "Database Performance Metrics"
          period  = 300
          yAxis = {
            left = {
              min = 0
              max = 100
            }
          }
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["Healthcare/Security", "FailedLoginAttempts"],
            ["Healthcare/Compliance", "PHIAccessCount"],
            ["Healthcare/DataQuality", "DataQualityScore"]
          ]
          view    = "timeSeries"
          stacked = false
          region  = var.aws_region
          title   = "Security and Compliance Metrics"
          period  = 300
        }
      },
      {
        type   = "log"
        x      = 0
        y      = 6
        width  = 24
        height = 6

        properties = {
          query   = "SOURCE '${aws_cloudwatch_log_group.security_audit_logs.name}' | fields @timestamp, eventName, sourceIPAddress, userIdentity.type\n| filter eventName like /Login/\n| stats count() by sourceIPAddress\n| sort count desc\n| limit 10"
          region  = var.aws_region
          title   = "Top 10 Login Sources (Security Monitoring)"
          view    = "table"
        }
      },
      {
        type   = "number"
        x      = 0
        y      = 12
        width  = 6
        height = 3

        properties = {
          metrics = [
            ["Healthcare/DataQuality", "DataQualityScore"]
          ]
          view   = "singleValue"
          region = var.aws_region
          title  = "Current Data Quality Score"
          period = 300
        }
      },
      {
        type   = "number"
        x      = 6
        y      = 12
        width  = 6
        height = 3

        properties = {
          metrics = [
            ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier", var.db_instance_identifier]
          ]
          view   = "singleValue"
          region = var.aws_region
          title  = "Active Database Connections"
          period = 300
        }
      },
      {
        type   = "number"
        x      = 12
        y      = 12
        width  = 6
        height = 3

        properties = {
          metrics = [
            ["Healthcare/Compliance", "PHIAccessCount"]
          ]
          view   = "singleValue"
          region = var.aws_region
          title  = "PHI Access Events (Last Hour)"
          period = 3600
          stat   = "Sum"
        }
      },
      {
        type   = "number"
        x      = 18
        y      = 12
        width  = 6
        height = 3

        properties = {
          metrics = [
            ["Healthcare/Security", "FailedLoginAttempts"]
          ]
          view   = "singleValue"
          region = var.aws_region
          title  = "Failed Login Attempts"
          period = 3600
          stat   = "Sum"
        }
      }
    ]
  })

  tags = local.common_tags
}

# ============================================================================
# CLOUDWATCH INSIGHTS QUERIES
# Pre-defined log analysis queries for healthcare compliance
# ============================================================================

resource "aws_cloudwatch_query_definition" "phi_access_analysis" {
  name = "${local.resource_prefix}-phi-access-analysis"

  log_group_names = [
    aws_cloudwatch_log_group.security_audit_logs.name,
    aws_cloudwatch_log_group.application_logs.name
  ]

  query_string = <<-EOT
    fields @timestamp, @message, userIdentity.type, sourceIPAddress, eventName
    | filter @message like /PHI/
    | filter @message like /access/
    | stats count() by userIdentity.type, sourceIPAddress
    | sort count desc
    | limit 25
  EOT
}

resource "aws_cloudwatch_query_definition" "database_slow_queries" {
  name = "${local.resource_prefix}-database-slow-queries"

  log_group_names = [
    aws_cloudwatch_log_group.database_logs.name
  ]

  query_string = <<-EOT
    fields @timestamp, @message
    | filter @message like /slow query/
    | parse @message "duration: * ms" as duration
    | filter duration > 1000
    | sort @timestamp desc
    | limit 50
  EOT
}

resource "aws_cloudwatch_query_definition" "security_incidents" {
  name = "${local.resource_prefix}-security-incidents"

  log_group_names = [
    aws_cloudwatch_log_group.security_audit_logs.name
  ]

  query_string = <<-EOT
    fields @timestamp, @message, eventName, sourceIPAddress, userIdentity.type
    | filter eventName in ["ConsoleLogin", "AssumeRole", "GetSessionToken"]
    | filter errorCode exists
    | stats count() by sourceIPAddress, eventName
    | sort count desc
  EOT
}