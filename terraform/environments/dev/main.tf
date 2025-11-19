# Development Environment Infrastructure
# This configuration creates a cost-optimized development environment for healthcare analytics
# Includes minimal resources for development and testing purposes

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
  # Configure this after running setup-aws-env.sh dev
  backend "s3" {
    # These values will be provided by the setup script
    # bucket = "healthcare-analytics-terraform-state-dev"
    # key    = "dev/terraform.tfstate"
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
      CostCenter  = "Development"
      DataClassification = "Synthetic"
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

  # Environment-specific settings for development
  environment_config = {
    # Cost optimization settings for dev environment
    db_instance_class           = "db.t3.micro"    # Smallest instance for cost savings
    glue_job_worker_type       = "G.1X"           # Standard worker for dev
    glue_job_number_of_workers = 2                # Minimal workers for cost
    enable_nat_gateway         = false            # Disable NAT for cost savings
    enable_detailed_monitoring = false            # Disable detailed monitoring
    create_read_replica        = false            # No read replica in dev

    # Development-friendly settings
    db_deletion_protection     = false            # Allow deletion in dev
    db_backup_retention_period = 1               # Minimal backup retention
    cloudwatch_log_retention   = 7               # Short log retention
  }

  # Common tags for all resources in this environment
  common_tags = merge(var.tags, {
    Environment = var.environment
    CostProfile = "Development"
  })
}

# ============================================================================
# KMS KEY FOR ENCRYPTION
# Development encryption key with shorter deletion window
# ============================================================================

resource "aws_kms_key" "healthcare_dev" {
  description             = "KMS key for healthcare analytics development environment"
  deletion_window_in_days = 7
  enable_key_rotation     = true

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${var.environment}-encryption-key"
    Purpose = "synthetic-data-encryption"
  })
}

resource "aws_kms_alias" "healthcare_dev" {
  name          = "alias/${var.project_name}-${var.environment}"
  target_key_id = aws_kms_key.healthcare_dev.key_id
}

# ============================================================================
# NETWORKING MODULE
# Creates VPC, subnets, security groups with cost-optimized configuration
# ============================================================================

module "networking" {
  source = "../../modules/networking"

  project_name               = var.project_name
  environment               = var.environment
  vpc_cidr                  = var.vpc_cidr
  availability_zones        = var.availability_zones
  enable_nat_gateway        = local.environment_config.enable_nat_gateway
  management_cidr_blocks    = var.management_cidr_blocks
  kms_key_arn              = aws_kms_key.healthcare_dev.arn
  tags                     = local.common_tags
}

# ============================================================================
# STORAGE MODULE
# Creates S3 buckets with cost-optimized configuration for development
# ============================================================================

module "storage" {
  source = "../../modules/storage"

  project_name     = var.project_name
  environment     = var.environment
  kms_key_id      = aws_kms_key.healthcare_dev.arn
  tags            = local.common_tags

  # Development-specific storage configuration
  data_retention_days        = 90     # Short retention for dev
  temp_file_retention_days   = 3      # Very short temp retention
  log_retention_days         = 30     # Short log retention
  enable_versioning          = false  # Disable versioning for cost
  enable_intelligent_tiering = false  # Disable for cost simplicity

  depends_on = [module.networking]
}

# ============================================================================
# IAM MODULE
# Creates roles and policies with development-appropriate permissions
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
  kms_key_arn = aws_kms_key.healthcare_dev.arn

  # GitHub OIDC configuration for development deployments
  enable_github_oidc = var.enable_github_oidc
  github_org        = var.github_org
  github_repo       = var.github_repo

  tags = local.common_tags

  depends_on = [module.storage]
}

# ============================================================================
# DATABASE MODULE
# Creates RDS PostgreSQL with cost-optimized configuration
# ============================================================================

module "database" {
  source = "../../modules/database"

  project_name                = var.project_name
  environment                = var.environment
  database_subnet_ids        = module.networking.database_subnet_ids
  database_security_group_id = module.networking.database_security_group_id
  kms_key_arn               = aws_kms_key.healthcare_dev.arn

  # Development-specific database configuration
  db_instance_class          = local.environment_config.db_instance_class
  db_allocated_storage       = 20                # Small storage for dev
  db_max_allocated_storage   = 50                # Limited auto-scaling
  db_backup_retention_period = local.environment_config.db_backup_retention_period
  db_deletion_protection     = local.environment_config.db_deletion_protection
  enable_detailed_monitoring = local.environment_config.enable_detailed_monitoring
  create_read_replica        = local.environment_config.create_read_replica
  multi_az                   = false             # Single AZ for cost savings

  tags = local.common_tags

  depends_on = [module.networking, aws_kms_key.healthcare_dev]
}

# ============================================================================
# GLUE MODULE
# Creates AWS Glue resources with cost-optimized configuration
# ============================================================================

module "glue" {
  source = "../../modules/glue"

  project_name           = var.project_name
  environment           = var.environment
  aws_account_id        = local.aws_account_id
  aws_region            = local.aws_region
  glue_service_role_arn = module.iam.role_arns.glue_service
  kms_key_arn          = aws_kms_key.healthcare_dev.arn

  # S3 bucket names for Glue jobs
  data_bucket_name      = module.storage.bucket_names.data_lake
  scripts_bucket_name   = module.storage.bucket_names.scripts
  temp_bucket_name      = module.storage.bucket_names.temp
  logs_bucket_name      = module.storage.bucket_names.logs

  # Development-specific Glue configuration
  glue_worker_type       = local.environment_config.glue_job_worker_type
  glue_number_of_workers = local.environment_config.glue_job_number_of_workers
  glue_job_timeout       = 30                   # Short timeout for dev jobs
  enable_glue_workflows  = false                # Disable workflows for cost
  enable_crawler_schedule = false               # Manual crawlers in dev

  tags = local.common_tags

  depends_on = [module.storage, module.iam]
}

# ============================================================================
# ATHENA MODULE
# Creates Athena workgroups with cost controls for development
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
  kms_key_arn = aws_kms_key.healthcare_dev.arn

  # Authorized roles for query access
  authorized_role_arns = [
    module.iam.role_arns.application,
    module.iam.role_arns.athena_service
  ]

  # Development-specific Athena configuration
  create_development_workgroup   = true         # Create dev workgroup
  dev_bytes_scanned_cutoff      = 1073741824   # 1GB limit for cost control
  enable_cost_monitoring        = true         # Monitor costs even in dev
  enable_cloudwatch_dashboard   = false        # Disable dashboard for cost
  data_scan_alarm_threshold     = 5368709120   # 5GB threshold
  enable_named_queries          = true         # Create sample queries

  tags = local.common_tags

  depends_on = [module.storage, module.glue, module.iam]
}

# ============================================================================
# MONITORING MODULE
# Creates basic monitoring with cost-optimized configuration
# ============================================================================

module "monitoring" {
  source = "../../modules/monitoring"

  project_name    = var.project_name
  environment    = var.environment
  aws_account_id = local.aws_account_id
  aws_region     = local.aws_region

  # KMS encryption for logs
  kms_key_arn = aws_kms_key.healthcare_dev.arn

  # S3 bucket ARNs for audit logging
  data_bucket_arn = module.storage.bucket_arns.data_lake
  logs_bucket_arn = module.storage.bucket_arns.logs

  # Database monitoring
  db_instance_identifier = module.database.db_instance_identifier

  # Development-specific monitoring configuration
  log_retention_days               = local.environment_config.cloudwatch_log_retention
  enable_multi_region_trail       = false   # Single region for cost
  enable_hipaa_compliance_monitoring = false # Not needed for synthetic data
  enable_phi_access_tracking       = false  # No PHI in development
  phi_access_threshold             = 1000   # High threshold for dev

  # Basic monitoring for development
  enable_cost_monitoring           = false  # Not critical for dev
  enable_security_monitoring       = true   # Basic security monitoring
  enable_data_quality_monitoring   = true   # Important for development
  enable_executive_dashboard       = false  # Not needed in dev

  tags = local.common_tags

  depends_on = [module.database, module.storage]
}