# Healthcare Analytics Amazon Athena Module
# Creates and configures Athena workgroups, databases, and query optimization
# Implements HIPAA-compliant analytics with proper access controls and monitoring

# Local variables for consistent resource naming and configuration
locals {
  # Common tags for all Athena resources
  common_tags = merge(var.tags, {
    Module     = "athena"
    Purpose    = "healthcare-analytics"
    Compliance = "HIPAA"
  })

  # Resource naming convention
  resource_prefix = "${var.project_name}-${var.environment}"

  # Common result configuration for all workgroups
  result_configuration = {
    output_location                = "s3://${var.athena_results_bucket_name}/queries/"
    encryption_configuration_type  = "SSE_KMS"
    encryption_configuration_key   = var.kms_key_arn
  }
}

# ============================================================================
# PRIMARY ATHENA WORKGROUP
# Main workgroup for healthcare analytics queries with cost controls
# ============================================================================

resource "aws_athena_workgroup" "healthcare_analytics" {
  name        = "${local.resource_prefix}-analytics-workgroup"
  description = "Healthcare analytics workgroup for ${var.environment} environment with HIPAA compliance"
  state       = "ENABLED"

  configuration {
    # Enforce query result encryption for HIPAA compliance
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = var.enable_cloudwatch_metrics

    # Query result location and encryption
    result_configuration {
      output_location = local.result_configuration.output_location

      encryption_configuration {
        encryption_option = local.result_configuration.encryption_configuration_type
        kms_key          = local.result_configuration.encryption_configuration_key
      }
    }

    # Engine version for performance and features
    engine_version {
      selected_engine_version = var.athena_engine_version
    }

    # Cost control and resource management
    dynamic "execution_role" {
      for_each = var.athena_execution_role_arn != "" ? [1] : []
      content {
        role_arn = var.athena_execution_role_arn
      }
    }
  }

  # Force workgroup configuration on all queries
  force_destroy = var.force_destroy_workgroup

  tags = local.common_tags
}

# ============================================================================
# DEVELOPMENT WORKGROUP
# Separate workgroup for development queries with different cost controls
# ============================================================================

resource "aws_athena_workgroup" "development" {
  count = var.create_development_workgroup ? 1 : 0

  name        = "${local.resource_prefix}-dev-workgroup"
  description = "Development workgroup for healthcare analytics with cost limits"
  state       = "ENABLED"

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true

    result_configuration {
      output_location = "s3://${var.athena_results_bucket_name}/dev-queries/"

      encryption_configuration {
        encryption_option = "SSE_KMS"
        kms_key          = var.kms_key_arn
      }
    }

    # Bytes scanned cutoff for cost control in development
    bytes_scanned_cutoff_per_query = var.dev_bytes_scanned_cutoff

    engine_version {
      selected_engine_version = var.athena_engine_version
    }
  }

  force_destroy = var.force_destroy_workgroup

  tags = merge(local.common_tags, {
    Purpose = "development-analytics"
  })
}

# ============================================================================
# ATHENA DATA SOURCE
# Configure Athena to use Glue Data Catalog for healthcare tables
# ============================================================================

resource "aws_athena_data_catalog" "glue_catalog" {
  name        = "${local.resource_prefix}-glue-catalog"
  description = "Glue Data Catalog integration for healthcare analytics"
  type        = "GLUE"

  parameters = {
    "catalog-id" = var.aws_account_id
  }

  tags = local.common_tags
}

# ============================================================================
# ATHENA NAMED QUERIES
# Pre-defined queries for common healthcare analytics use cases
# ============================================================================

# Claims analysis query for fraud detection
resource "aws_athena_named_query" "claims_fraud_analysis" {
  name        = "${local.resource_prefix}-claims-fraud-analysis"
  description = "Query to identify potential fraudulent claims based on patterns"
  database    = var.glue_database_name
  workgroup   = aws_athena_workgroup.healthcare_analytics.name

  query = <<-EOT
    SELECT
      provider_id,
      COUNT(*) as claim_count,
      AVG(claim_amount) as avg_claim_amount,
      SUM(claim_amount) as total_amount,
      COUNT(DISTINCT patient_id) as unique_patients,
      COUNT(*) / COUNT(DISTINCT patient_id) as claims_per_patient,
      DATE_TRUNC('month', service_date) as service_month
    FROM "${var.glue_database_name}"."claims_processed"
    WHERE
      service_date >= CURRENT_DATE - INTERVAL '90' DAY
      AND claim_status = 'PAID'
      AND is_valid = 'true'
    GROUP BY
      provider_id,
      DATE_TRUNC('month', service_date)
    HAVING
      COUNT(*) > 100  -- High volume providers
      OR AVG(claim_amount) > (
        SELECT AVG(claim_amount) * 2
        FROM "${var.glue_database_name}"."claims_processed"
        WHERE service_date >= CURRENT_DATE - INTERVAL '90' DAY
      )  -- Claims with amounts significantly above average
    ORDER BY
      total_amount DESC,
      claims_per_patient DESC
  EOT

  tags = local.common_tags
}

# Patient risk stratification query
resource "aws_athena_named_query" "patient_risk_stratification" {
  name        = "${local.resource_prefix}-patient-risk-stratification"
  description = "Query to stratify patients by risk level for care management"
  database    = var.glue_database_name
  workgroup   = aws_athena_workgroup.healthcare_analytics.name

  query = <<-EOT
    WITH patient_metrics AS (
      SELECT
        p.patient_id,
        p.risk_tier,
        p.total_claims_count,
        p.total_claims_amount,
        p.avg_risk_score,
        COUNT(c.claim_id) as recent_claims,
        SUM(c.claim_amount) as recent_amount,
        AVG(c.risk_score) as recent_avg_risk,
        COUNT(DISTINCT c.diagnosis_code) as unique_diagnoses,
        MAX(c.service_date) as last_service_date
      FROM "${var.glue_database_name}"."patients_raw" p
      LEFT JOIN "${var.glue_database_name}"."claims_processed" c
        ON p.patient_id = c.patient_id
        AND c.service_date >= CURRENT_DATE - INTERVAL '180' DAY
      GROUP BY
        p.patient_id, p.risk_tier, p.total_claims_count,
        p.total_claims_amount, p.avg_risk_score
    )
    SELECT
      patient_id,
      risk_tier,
      CASE
        WHEN recent_claims > 10 AND recent_avg_risk > 7 THEN 'High Risk - Immediate Intervention'
        WHEN recent_claims > 5 AND recent_avg_risk > 5 THEN 'Medium Risk - Monitor Closely'
        WHEN recent_claims > 0 AND recent_avg_risk > 3 THEN 'Low Risk - Routine Care'
        ELSE 'Inactive - No Recent Claims'
      END as care_management_priority,
      recent_claims,
      recent_amount,
      recent_avg_risk,
      unique_diagnoses,
      last_service_date,
      DATEDIFF('day', last_service_date, CURRENT_DATE) as days_since_last_visit
    FROM patient_metrics
    ORDER BY
      recent_avg_risk DESC,
      recent_claims DESC
  EOT

  tags = local.common_tags
}

# Cost analysis query for financial reporting
resource "aws_athena_named_query" "cost_analysis_dashboard" {
  name        = "${local.resource_prefix}-cost-analysis-dashboard"
  description = "Healthcare cost analysis query for executive dashboard"
  database    = var.glue_database_name
  workgroup   = aws_athena_workgroup.healthcare_analytics.name

  query = <<-EOT
    SELECT
      DATE_TRUNC('month', service_date) as service_month,
      diagnosis_category,
      procedure_type,
      COUNT(*) as claim_count,
      SUM(claim_amount) as total_cost,
      AVG(claim_amount) as avg_cost_per_claim,
      COUNT(DISTINCT patient_id) as unique_patients,
      SUM(claim_amount) / COUNT(DISTINCT patient_id) as cost_per_patient,
      ROUND(
        SUM(claim_amount) * 100.0 /
        SUM(SUM(claim_amount)) OVER (PARTITION BY DATE_TRUNC('month', service_date)),
        2
      ) as percentage_of_monthly_total
    FROM "${var.glue_database_name}"."claims_processed"
    WHERE
      service_date >= CURRENT_DATE - INTERVAL '12' MONTH
      AND claim_status = 'PAID'
      AND is_valid = 'true'
    GROUP BY
      DATE_TRUNC('month', service_date),
      diagnosis_category,
      procedure_type
    ORDER BY
      service_month DESC,
      total_cost DESC
  EOT

  tags = local.common_tags
}

# Provider performance analysis
resource "aws_athena_named_query" "provider_performance_analysis" {
  name        = "${local.resource_prefix}-provider-performance"
  description = "Provider performance metrics for network optimization"
  database    = var.glue_database_name
  workgroup   = aws_athena_workgroup.healthcare_analytics.name

  query = <<-EOT
    WITH provider_metrics AS (
      SELECT
        c.provider_id,
        COUNT(*) as total_claims,
        COUNT(DISTINCT c.patient_id) as unique_patients,
        SUM(c.claim_amount) as total_revenue,
        AVG(c.claim_amount) as avg_claim_amount,
        AVG(c.risk_score) as avg_risk_score,
        COUNT(CASE WHEN c.claim_status = 'PAID' THEN 1 END) * 100.0 / COUNT(*) as payment_rate,
        COUNT(CASE WHEN c.claim_status = 'DENIED' THEN 1 END) * 100.0 / COUNT(*) as denial_rate,
        COUNT(DISTINCT c.diagnosis_code) as diagnosis_diversity,
        DATE_DIFF('day', MIN(c.service_date), MAX(c.service_date)) + 1 as active_days
      FROM "${var.glue_database_name}"."claims_processed" c
      WHERE
        c.service_date >= CURRENT_DATE - INTERVAL '365' DAY
      GROUP BY c.provider_id
    )
    SELECT
      pm.*,
      total_claims / NULLIF(active_days, 0) as claims_per_day,
      total_revenue / NULLIF(unique_patients, 0) as revenue_per_patient,
      CASE
        WHEN payment_rate >= 95 AND denial_rate <= 5 THEN 'Excellent'
        WHEN payment_rate >= 90 AND denial_rate <= 10 THEN 'Good'
        WHEN payment_rate >= 80 AND denial_rate <= 20 THEN 'Fair'
        ELSE 'Needs Improvement'
      END as performance_rating,
      CASE
        WHEN total_claims >= 1000 THEN 'High Volume'
        WHEN total_claims >= 500 THEN 'Medium Volume'
        ELSE 'Low Volume'
      END as volume_category
    FROM provider_metrics pm
    WHERE total_claims >= 10  -- Filter out providers with very low activity
    ORDER BY total_revenue DESC
  EOT

  tags = local.common_tags
}

# ============================================================================
# CLOUDWATCH DASHBOARD
# Custom dashboard for Athena query monitoring and cost tracking
# ============================================================================

resource "aws_cloudwatch_dashboard" "athena_monitoring" {
  count          = var.enable_cloudwatch_dashboard ? 1 : 0
  dashboard_name = "${local.resource_prefix}-athena-monitoring"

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
            ["AWS/Athena", "QueryExecutionTime", "WorkGroup", aws_athena_workgroup.healthcare_analytics.name],
            [".", "DataScannedInBytes", ".", "."],
            [".", "QueryQueueTime", ".", "."]
          ]
          view    = "timeSeries"
          stacked = false
          region  = var.aws_region
          title   = "Athena Query Performance Metrics"
          period  = 300
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/Athena", "SuccessfulQueryCount", "WorkGroup", aws_athena_workgroup.healthcare_analytics.name],
            [".", "FailedQueryCount", ".", "."],
            [".", "CancelledQueryCount", ".", "."]
          ]
          view    = "timeSeries"
          stacked = false
          region  = var.aws_region
          title   = "Athena Query Status Counts"
          period  = 300
        }
      }
    ]
  })

  tags = local.common_tags
}

# ============================================================================
# CLOUDWATCH ALARMS
# Monitoring and alerting for Athena query performance and costs
# ============================================================================

# Alarm for high data scan costs
resource "aws_cloudwatch_metric_alarm" "high_data_scan_cost" {
  count = var.enable_cost_monitoring ? 1 : 0

  alarm_name          = "${local.resource_prefix}-athena-high-data-scan"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "DataScannedInBytes"
  namespace           = "AWS/Athena"
  period              = "300"
  statistic           = "Sum"
  threshold           = var.data_scan_alarm_threshold
  alarm_description   = "This metric monitors Athena data scan volume for cost control"
  alarm_actions       = var.sns_topic_arn != "" ? [var.sns_topic_arn] : []

  dimensions = {
    WorkGroup = aws_athena_workgroup.healthcare_analytics.name
  }

  tags = local.common_tags
}

# Alarm for query failures
resource "aws_cloudwatch_metric_alarm" "query_failures" {
  count = var.enable_failure_monitoring ? 1 : 0

  alarm_name          = "${local.resource_prefix}-athena-query-failures"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "FailedQueryCount"
  namespace           = "AWS/Athena"
  period              = "300"
  statistic           = "Sum"
  threshold           = var.query_failure_threshold
  alarm_description   = "This metric monitors Athena query failures"
  alarm_actions       = var.sns_topic_arn != "" ? [var.sns_topic_arn] : []

  dimensions = {
    WorkGroup = aws_athena_workgroup.healthcare_analytics.name
  }

  tags = local.common_tags
}

# ============================================================================
# ATHENA QUERY RESULT BUCKET POLICY
# Secure access policy for Athena query results
# ============================================================================

data "aws_iam_policy_document" "athena_results_bucket_policy" {
  # Allow Athena service to write query results
  statement {
    sid    = "AthenaQueryResultsAccess"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["athena.amazonaws.com"]
    }

    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject"
    ]

    resources = [
      "${var.athena_results_bucket_arn}/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [var.aws_account_id]
    }
  }

  # Allow authorized roles to access query results
  statement {
    sid    = "AuthorizedRoleAccess"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = var.authorized_role_arns
    }

    actions = [
      "s3:GetObject",
      "s3:ListBucket"
    ]

    resources = [
      var.athena_results_bucket_arn,
      "${var.athena_results_bucket_arn}/*"
    ]

    # Require encryption for all access
    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["aws:kms"]
    }
  }

  # Deny unencrypted uploads
  statement {
    sid    = "DenyUnencryptedUploads"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:PutObject"]

    resources = ["${var.athena_results_bucket_arn}/*"]

    condition {
      test     = "StringNotEquals"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["aws:kms"]
    }
  }
}

# Apply the bucket policy
resource "aws_s3_bucket_policy" "athena_results_policy" {
  bucket = var.athena_results_bucket_name
  policy = data.aws_iam_policy_document.athena_results_bucket_policy.json
}