# Staging Environment Infrastructure
# This configuration creates a production-like staging environment for healthcare analytics
# Includes full feature testing with realistic data volumes and monitoring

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
  # Configure this after running setup-aws-env.sh staging
  backend "s3" {
    # These values will be provided by the setup script
    # bucket = "healthcare-analytics-terraform-state-staging"
    # key    = "staging/terraform.tfstate"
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
      CostCenter  = "Staging"
      DataClassification = "PHI-Test"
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

  # Environment-specific settings for staging (production-like)
  environment_config = {
    # Production-like instance sizes for realistic testing
    db_instance_class           = "db.r6g.large"      # Memory-optimized for performance testing
    glue_job_worker_type       = "G.1X"              # Standard worker type
    glue_job_number_of_workers = 5                   # Moderate worker count
    enable_nat_gateway         = true                # Enable for security testing
    enable_detailed_monitoring = true                # Full monitoring for testing
    create_read_replica        = true                # Test read replica functionality

    # Production-like data protection
    db_deletion_protection     = true                # Protect against accidental deletion
    db_backup_retention_period = 7                  # Weekly backups
    cloudwatch_log_retention   = 90                 # Extended log retention

    # HIPAA compliance settings
    enable_encryption          = true                # Encrypt all data
    enable_audit_logging       = true                # Full audit trail
    enable_compliance_monitoring = true              # Monitor compliance metrics
  }

  # Common tags for all resources in this environment
  common_tags = merge(var.tags, {
    Environment = var.environment
    CostProfile = "Staging"
    DataSensitivity = "PHI-Test"
    ComplianceLevel = "HIPAA-Testing"
  })
}

# ============================================================================
# KMS KEY FOR ENCRYPTION
# Central encryption key for all healthcare data in staging
# ============================================================================

resource "aws_kms_key" "healthcare_staging" {
  description             = "KMS key for healthcare analytics staging environment"
  deletion_window_in_days = 7
  enable_key_rotation     = true

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-encryption-key"
    Purpose = "healthcare-data-encryption"
  })
}

resource "aws_kms_alias" "healthcare_staging" {
  name          = "alias/${var.project_name}-${var.environment}"
  target_key_id = aws_kms_key.healthcare_staging.key_id
}

# ============================================================================
# NETWORKING MODULE
# Creates VPC, subnets, security groups with production-like configuration
# ============================================================================

module "networking" {
  source = "../../modules/networking"

  project_name               = var.project_name
  environment               = var.environment
  vpc_cidr                  = var.vpc_cidr
  availability_zones        = var.availability_zones
  enable_nat_gateway        = local.environment_config.enable_nat_gateway
  management_cidr_blocks    = var.management_cidr_blocks
  enable_flow_logs          = true  # Enable VPC flow logs for security monitoring
  kms_key_arn              = aws_kms_key.healthcare_staging.arn
  tags                     = local.common_tags
}

# ============================================================================
# STORAGE MODULE
# Creates S3 buckets with production-like configuration and encryption
# ============================================================================

module "storage" {
  source = "../../modules/storage"

  project_name     = var.project_name
  environment     = var.environment
  kms_key_id      = aws_kms_key.healthcare_staging.arn
  tags            = local.common_tags

  # Staging-specific storage configuration
  data_retention_days        = 365    # 1 year retention for testing
  temp_file_retention_days   = 14     # Extended temp retention
  log_retention_days         = 365    # Extended log retention
  enable_versioning          = true   # Enable versioning for data protection
  enable_intelligent_tiering = true   # Cost optimization

  depends_on = [module.networking]
}

# ============================================================================
# IAM MODULE
# Creates roles and policies with staging-appropriate permissions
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
  kms_key_arn = aws_kms_key.healthcare_staging.arn

  # GitHub OIDC configuration for staging deployments
  enable_github_oidc = var.enable_github_oidc
  github_org        = var.github_org
  github_repo       = var.github_repo

  tags = local.common_tags

  depends_on = [module.storage]
}

# ============================================================================
# DATABASE MODULE
# Creates RDS PostgreSQL with production-like configuration
# ============================================================================

module "database" {
  source = "../../modules/database"

  project_name                = var.project_name
  environment                = var.environment
  database_subnet_ids        = module.networking.database_subnet_ids
  database_security_group_id = module.networking.database_security_group_id
  kms_key_arn               = aws_kms_key.healthcare_staging.arn

  # Staging-specific database configuration
  db_instance_class          = local.environment_config.db_instance_class
  db_allocated_storage       = 100               # Larger storage for testing
  db_max_allocated_storage   = 500               # Auto-scaling enabled
  db_backup_retention_period = local.environment_config.db_backup_retention_period
  db_deletion_protection     = local.environment_config.db_deletion_protection
  enable_detailed_monitoring = local.environment_config.enable_detailed_monitoring
  create_read_replica        = local.environment_config.create_read_replica
  multi_az                   = true              # Multi-AZ for availability testing

  tags = local.common_tags

  depends_on = [module.networking, aws_kms_key.healthcare_staging]
}

# ============================================================================
# GLUE MODULE
# Creates AWS Glue resources for ETL processing
# ============================================================================

module "glue" {
  source = "../../modules/glue"

  project_name           = var.project_name
  environment           = var.environment
  aws_account_id        = local.aws_account_id
  aws_region            = local.aws_region
  glue_service_role_arn = module.iam.role_arns.glue_service
  kms_key_arn          = aws_kms_key.healthcare_staging.arn

  # S3 bucket names for Glue jobs
  data_bucket_name      = module.storage.bucket_names.data_lake
  scripts_bucket_name   = module.storage.bucket_names.scripts
  temp_bucket_name      = module.storage.bucket_names.temp
  logs_bucket_name      = module.storage.bucket_names.logs

  # Staging-specific Glue configuration
  glue_worker_type       = local.environment_config.glue_job_worker_type
  glue_number_of_workers = local.environment_config.glue_job_number_of_workers
  glue_job_timeout       = 60                   # Extended timeout for larger datasets
  enable_glue_workflows  = true                 # Test workflow orchestration
  enable_data_quality_monitoring = true         # Full data quality monitoring

  tags = local.common_tags

  depends_on = [module.storage, module.iam]
}

# ============================================================================
# ATHENA MODULE
# Creates Athena workgroups and query optimization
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
  kms_key_arn = aws_kms_key.healthcare_staging.arn

  # Authorized roles for query access
  authorized_role_arns = [
    module.iam.role_arns.application,
    module.iam.role_arns.athena_service
  ]

  # Staging-specific Athena configuration
  create_development_workgroup   = true         # Create dev workgroup for testing
  enable_cost_monitoring        = true         # Monitor query costs
  enable_cloudwatch_dashboard   = true         # Create monitoring dashboard
  data_scan_alarm_threshold     = 53687091200  # 50GB threshold for staging
  enable_named_queries          = true         # Create healthcare analytics queries

  tags = local.common_tags

  depends_on = [module.storage, module.glue, module.iam]
}

# ============================================================================
# MONITORING MODULE
# Creates comprehensive monitoring and alerting
# ============================================================================

module "monitoring" {
  source = "../../modules/monitoring"

  project_name    = var.project_name
  environment    = var.environment
  aws_account_id = local.aws_account_id
  aws_region     = local.aws_region

  # KMS encryption for logs
  kms_key_arn = aws_kms_key.healthcare_staging.arn

  # S3 bucket ARNs for audit logging
  data_bucket_arn = module.storage.bucket_arns.data_lake
  logs_bucket_arn = module.storage.bucket_arns.logs

  # Database monitoring
  db_instance_identifier = module.database.db_instance_identifier

  # Staging-specific monitoring configuration
  log_retention_days               = local.environment_config.cloudwatch_log_retention
  enable_multi_region_trail       = true    # Multi-region audit trail
  enable_hipaa_compliance_monitoring = true  # HIPAA compliance monitoring
  enable_phi_access_tracking       = true   # Track PHI data access
  phi_access_threshold             = 200    # Higher threshold for staging testing

  # Enhanced monitoring for staging
  enable_cost_monitoring           = true   # Monitor costs
  enable_security_monitoring       = true   # Security incident detection
  enable_data_quality_monitoring   = true   # Data quality alerts
  enable_executive_dashboard       = true   # Create executive dashboard

  tags = local.common_tags

  depends_on = [module.database, module.storage]
}