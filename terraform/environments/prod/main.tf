# Production Environment Infrastructure
# This configuration creates a high-availability, HIPAA-compliant production environment
# Includes enterprise-grade security, monitoring, and data protection for real PHI data

terraform {
  required_version = ">= 1.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.4"
    }
  }

  # Backend configuration for state management
  # Configure this after running setup-aws-env.sh prod
  backend "s3" {
    # These values will be provided by the setup script
    # bucket = "healthcare-analytics-terraform-state-prod"
    # key    = "prod/terraform.tfstate"
    # region = "us-east-1"
    # encrypt = true
    # dynamodb_table = "healthcare-analytics-terraform-locks"
  }
}

# AWS Provider configuration
provider "aws" {
  region = var.aws_region

  # Default tags applied to all resources
  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
      Owner       = "DataEngineering"
      Purpose     = "HealthcareAnalytics"
      CostCenter  = "Production"
      DataClassification = "PHI"
      ComplianceLevel = "HIPAA-Required"
      BusinessCriticality = "High"
    }
  }
}

# Data sources for existing resources
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# Local values for environment-specific configurations
locals {
  # Account and region information
  aws_account_id = data.aws_caller_identity.current.account_id
  aws_region     = data.aws_region.current.name

  # Environment-specific settings for production (enterprise-grade)
  environment_config = {
    # High-performance instance sizes for production workloads
    db_instance_class           = "db.r6g.xlarge"    # Large memory-optimized instance
    glue_job_worker_type       = "G.2X"             # Larger workers for production
    glue_job_number_of_workers = 10                 # Higher worker count
    enable_nat_gateway         = true               # Required for security
    enable_detailed_monitoring = true               # Full monitoring required
    create_read_replica        = true               # Read replica for performance

    # Enterprise data protection
    db_deletion_protection     = true               # Prevent accidental deletion
    db_backup_retention_period = 35                 # 35-day backup retention
    cloudwatch_log_retention   = 2555               # 7 years for HIPAA compliance

    # Maximum security and compliance
    enable_encryption          = true               # Encrypt everything
    enable_audit_logging       = true               # Complete audit trail
    enable_compliance_monitoring = true             # Continuous compliance monitoring
    enable_multi_az            = true               # Multi-AZ for high availability
    enable_performance_insights = true              # Enhanced database monitoring
  }

  # Common tags for all resources in this environment
  common_tags = merge(var.tags, {
    Environment = var.environment
    CostProfile = "Production"
    DataSensitivity = "PHI"
    ComplianceLevel = "HIPAA-Required"
    BackupRequired = "true"
    MonitoringLevel = "Enhanced"
  })
}

# ============================================================================
# KMS KEY FOR ENCRYPTION
# Customer-managed encryption key for all healthcare PHI data in production
# ============================================================================

resource "aws_kms_key" "healthcare_production" {
  description             = "KMS key for healthcare analytics production environment - PHI data encryption"
  deletion_window_in_days = 30  # Extended deletion window for production
  enable_key_rotation     = true
  multi_region           = false  # Single region for data sovereignty

  # Key policy for production access control
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "Enable IAM User Permissions"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${local.aws_account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "Allow CloudTrail encryption"
        Effect = "Allow"
        Principal = {
          Service = "cloudtrail.amazonaws.com"
        }
        Action = [
          "kms:Decrypt",
          "kms:DescribeKey",
          "kms:Encrypt",
          "kms:GenerateDataKey",
          "kms:ReEncrypt*"
        ]
        Resource = "*"
      }
    ]
  })

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-encryption-key"
    Purpose = "phi-data-encryption"
    CriticalResource = "true"
  })
}

resource "aws_kms_alias" "healthcare_production" {
  name          = "alias/${var.project_name}-${var.environment}"
  target_key_id = aws_kms_key.healthcare_production.key_id
}

# ============================================================================
# NETWORKING MODULE
# Creates VPC with enterprise-grade security and high availability
# ============================================================================

module "networking" {
  source = "../../modules/networking"

  project_name               = var.project_name
  environment               = var.environment
  vpc_cidr                  = var.vpc_cidr
  availability_zones        = var.availability_zones
  enable_nat_gateway        = local.environment_config.enable_nat_gateway
  management_cidr_blocks    = var.management_cidr_blocks
  enable_flow_logs          = true  # Required for security monitoring
  flow_logs_retention_days  = 2555  # 7-year retention for compliance
  enable_dns_hostnames      = true  # Enable for RDS connectivity
  enable_dns_support        = true  # Enable DNS support
  kms_key_arn              = aws_kms_key.healthcare_production.arn
  tags                     = local.common_tags
}

# ============================================================================
# STORAGE MODULE
# Creates S3 buckets with enterprise-grade security and lifecycle management
# ============================================================================

module "storage" {
  source = "../../modules/storage"

  project_name     = var.project_name
  environment     = var.environment
  kms_key_id      = aws_kms_key.healthcare_production.arn
  tags            = local.common_tags

  # Production storage configuration with HIPAA compliance
  data_retention_days        = 2555   # 7 years HIPAA requirement
  temp_file_retention_days   = 7      # Minimal temp retention
  log_retention_days         = 2555   # 7 years log retention
  enable_versioning          = true   # Required for data protection
  enable_intelligent_tiering = true   # Cost optimization
  enable_cross_region_replication = var.enable_cross_region_replication

  # Enhanced security for production
  block_public_access        = true   # Enforce no public access
  enable_bucket_notifications = true  # Enable for automated processing
  enable_access_logging      = true   # S3 access logging for audit

  depends_on = [module.networking]
}

# ============================================================================
# IAM MODULE
# Creates roles and policies with production security requirements
# ============================================================================

module "iam" {
  source = "../../modules/iam"

  project_name    = var.project_name
  environment    = var.environment
  aws_account_id = local.aws_account_id
  aws_region     = local.aws_region

  # S3 bucket ARNs for policy creation
  data_bucket_arn              = module.storage.bucket_arns.data_lake
  scripts_bucket_arn           = module.storage.bucket_arns.scripts
  temp_bucket_arn             = module.storage.bucket_arns.temp
  logs_bucket_arn             = module.storage.bucket_arns.logs
  athena_results_bucket_arn   = module.storage.bucket_arns.athena_results

  # KMS key for encryption policies
  kms_key_arn = aws_kms_key.healthcare_production.arn

  # GitHub OIDC configuration for production deployments
  enable_github_oidc = var.enable_github_oidc
  github_org        = var.github_org
  github_repo       = var.github_repo

  # Production security settings
  max_session_duration       = 3600   # 1-hour session limit
  require_mfa                = false   # Set to true if MFA is configured
  enable_permission_boundaries = false # Enable if using permission boundaries

  tags = local.common_tags

  depends_on = [module.storage]
}

# ============================================================================
# DATABASE MODULE
# Creates enterprise-grade RDS PostgreSQL with high availability
# ============================================================================

module "database" {
  source = "../../modules/database"

  project_name                = var.project_name
  environment                = var.environment
  database_subnet_ids        = module.networking.database_subnet_ids
  database_security_group_id = module.networking.database_security_group_id
  kms_key_arn               = aws_kms_key.healthcare_production.arn

  # Production database configuration
  db_instance_class          = local.environment_config.db_instance_class
  db_allocated_storage       = 500               # Large initial storage
  db_max_allocated_storage   = 2000              # Auto-scaling to 2TB
  db_backup_retention_period = local.environment_config.db_backup_retention_period
  db_deletion_protection     = local.environment_config.db_deletion_protection
  enable_detailed_monitoring = local.environment_config.enable_detailed_monitoring
  create_read_replica        = local.environment_config.create_read_replica
  multi_az                   = local.environment_config.enable_multi_az

  # Enhanced production features
  enable_performance_insights = local.environment_config.enable_performance_insights
  performance_insights_retention_period = 731  # 2 years retention
  backup_window              = "03:00-04:00"   # During low-traffic period
  maintenance_window         = "Sun:04:00-Sun:05:00"  # Weekly maintenance window

  # Security enhancements
  storage_encrypted          = true             # Encrypt storage
  auto_minor_version_upgrade = false            # Manual control over updates

  tags = local.common_tags

  depends_on = [module.networking, aws_kms_key.healthcare_production]
}

# ============================================================================
# GLUE MODULE
# Creates AWS Glue resources for enterprise ETL processing
# ============================================================================

module "glue" {
  source = "../../modules/glue"

  project_name           = var.project_name
  environment           = var.environment
  aws_account_id        = local.aws_account_id
  aws_region            = local.aws_region
  glue_service_role_arn = module.iam.role_arns.glue_service
  kms_key_arn          = aws_kms_key.healthcare_production.arn

  # S3 bucket names for Glue jobs
  data_bucket_name      = module.storage.bucket_names.data_lake
  scripts_bucket_name   = module.storage.bucket_names.scripts
  temp_bucket_name      = module.storage.bucket_names.temp
  logs_bucket_name      = module.storage.bucket_names.logs

  # Production Glue configuration
  glue_worker_type       = local.environment_config.glue_job_worker_type
  glue_number_of_workers = local.environment_config.glue_job_number_of_workers
  glue_job_timeout       = 120                  # Extended timeout for production
  glue_max_retries       = 3                    # More retries for reliability
  enable_glue_workflows  = true                 # Full workflow orchestration
  enable_data_quality_monitoring = true         # Comprehensive data quality
  enable_crawler_schedule = true                # Automated schema discovery

  # Production-specific features
  enable_job_bookmarks   = true                 # Incremental processing
  enable_spark_ui        = true                 # Performance monitoring
  auto_scaling_enabled   = true                 # Auto-scaling for variable loads

  # Healthcare compliance
  enable_phi_detection   = true                 # PHI detection and handling
  enable_hipaa_validation = true                # HIPAA compliance validation
  phi_masking_strategy   = "encrypt"            # Encrypt PHI in processing

  tags = local.common_tags

  depends_on = [module.storage, module.iam]
}

# ============================================================================
# ATHENA MODULE
# Creates Athena workgroups with enterprise query capabilities
# ============================================================================

module "athena" {
  source = "../../modules/athena"

  project_name          = var.project_name
  environment          = var.environment
  aws_account_id       = local.aws_account_id
  aws_region           = local.aws_region

  # S3 configuration for Athena
  athena_results_bucket_name = module.storage.bucket_names.athena_results
  athena_results_bucket_arn  = module.storage.bucket_arns.athena_results

  # Glue integration
  glue_database_name = module.glue.glue_catalog_database_name

  # KMS encryption
  kms_key_arn = aws_kms_key.healthcare_production.arn

  # Authorized roles for query access
  authorized_role_arns = [
    module.iam.role_arns.application,
    module.iam.role_arns.athena_service
  ]

  # Production Athena configuration
  athena_engine_version         = "Athena engine version 3"  # Latest engine
  create_development_workgroup  = false        # No dev workgroup in prod
  enable_cost_monitoring       = true          # Monitor query costs
  enable_failure_monitoring    = true          # Monitor query failures
  enable_cloudwatch_dashboard  = true          # Executive dashboard
  data_scan_alarm_threshold    = 107374182400  # 100GB threshold
  query_failure_threshold      = 3             # Lower tolerance for failures

  # Healthcare compliance
  enable_phi_query_logging     = true          # Log all PHI queries
  enable_hipaa_compliance_checks = true        # HIPAA compliance validation
  enable_fine_grained_access_control = true    # Fine-grained access
  audit_trail_enabled          = true          # Complete audit trail

  # Performance optimization
  enable_result_caching        = true          # Enable result caching
  enable_partition_projection  = true          # Optimize partitioned queries
  max_concurrent_queries       = 50            # Higher concurrency limit

  tags = local.common_tags

  depends_on = [module.storage, module.glue, module.iam]
}

# ============================================================================
# MONITORING MODULE
# Creates enterprise-grade monitoring, alerting, and compliance reporting
# ============================================================================

module "monitoring" {
  source = "../../modules/monitoring"

  project_name    = var.project_name
  environment    = var.environment
  aws_account_id = local.aws_account_id
  aws_region     = local.aws_region

  # KMS encryption for logs
  kms_key_arn = aws_kms_key.healthcare_production.arn

  # S3 bucket ARNs for audit logging
  data_bucket_arn = module.storage.bucket_arns.data_lake
  logs_bucket_arn = module.storage.bucket_arns.logs

  # Database monitoring
  db_instance_identifier = module.database.db_instance_identifier

  # Production monitoring configuration
  log_retention_days               = local.environment_config.cloudwatch_log_retention
  security_log_retention_days      = 2555   # 7 years for security logs
  enable_multi_region_trail       = true    # Multi-region audit trail
  enable_advanced_event_selectors = true    # Detailed audit logging

  # HIPAA compliance monitoring
  enable_hipaa_compliance_monitoring = true  # Full HIPAA compliance
  enable_phi_access_tracking       = true   # Track all PHI access
  phi_access_threshold             = 50     # Lower threshold for production
  enable_security_monitoring       = true   # Security threat detection
  security_alert_severity          = "critical"  # High-priority alerts

  # Comprehensive monitoring
  enable_cost_monitoring           = true   # Monitor and control costs
  enable_data_quality_monitoring   = true   # Data quality alerts
  enable_executive_dashboard       = true   # Executive-level dashboard
  enable_operational_dashboard     = true   # Operational dashboard
  data_quality_threshold           = 0.98   # Higher quality threshold

  # Production alerting
  monthly_budget_limit             = 5000   # $5000 monthly budget
  cost_alert_threshold_percentage  = 75     # Alert at 75% of budget
  failed_login_threshold           = 5      # Lower tolerance for failed logins
  database_cpu_threshold           = 70     # Lower CPU threshold

  # Compliance and audit
  enable_config_rules              = true   # AWS Config compliance rules
  enable_guardduty_integration     = true   # Threat detection
  compliance_report_frequency      = "daily" # Daily compliance reports

  tags = local.common_tags

  depends_on = [module.database, module.storage]
}

# ============================================================================
# OUTPUTS FOR PRODUCTION ENVIRONMENT
# ============================================================================

# KMS Key outputs
output "kms_key_id" {
  description = "Production KMS key ID for healthcare data encryption"
  value       = aws_kms_key.healthcare_production.id
}

output "kms_key_arn" {
  description = "Production KMS key ARN for healthcare data encryption"
  value       = aws_kms_key.healthcare_production.arn
}

# Environment configuration
output "environment_config" {
  description = "Production environment configuration summary"
  value = {
    environment = var.environment
    region     = local.aws_region
    account_id = local.aws_account_id

    database = {
      instance_class = local.environment_config.db_instance_class
      multi_az      = local.environment_config.enable_multi_az
      encrypted     = true
    }

    compliance = {
      hipaa_enabled    = true
      audit_logging    = true
      encryption       = true
      data_retention   = "7-years"
    }

    monitoring = {
      level           = "enterprise"
      retention_days  = local.environment_config.cloudwatch_log_retention
      alerts_enabled  = true
    }
  }
}