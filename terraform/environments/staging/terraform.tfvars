# Staging Environment Configuration
# This file contains production-like settings for staging environment
# Used for pre-production testing, integration testing, and performance validation

# Basic Configuration
project_name = "healthcare-analytics"
environment  = "staging"
aws_region   = "us-east-1"

# Network Configuration
vpc_cidr           = "10.1.0.0/16"
availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"]  # 3 AZs for redundancy

# Management Access (Update with your actual IP ranges)
management_cidr_blocks = [
  "10.0.0.0/8",   # Internal corporate network
  "172.16.0.0/12" # VPN network range
]

# Database Configuration (Balanced performance and cost)
db_instance_class           = "db.t3.small"    # Larger than dev, smaller than prod
db_allocated_storage       = 50
db_max_allocated_storage   = 200
db_backup_retention_period = 7                 # Weekly backups
db_deletion_protection     = true              # Protect against accidental deletion

# Glue Configuration (Moderate resources for realistic testing)
glue_job_worker_type       = "G.1X"
glue_job_number_of_workers = 5                 # More workers for performance testing
glue_job_timeout          = 60

# High Availability and Monitoring
enable_nat_gateway         = true              # Enable for realistic network setup
enable_detailed_monitoring = true              # Enable for performance testing
enable_spot_instances     = false              # Use on-demand for stability
schedule_enabled          = false              # Keep running for continuous testing

# S3 Configuration
s3_versioning_enabled = true                   # Enable versioning like production
s3_lifecycle_enabled  = true                   # Enable lifecycle management

# Monitoring Configuration
cloudwatch_log_retention_days = 30             # Longer retention for debugging
enable_detailed_monitoring    = true           # Enable for testing monitoring

# Security Configuration (Production-like security)
enable_encryption_at_rest     = true
enable_encryption_in_transit  = true

# Staging-specific Tags
tags = {
  Project     = "HealthcareAnalytics"
  Environment = "staging"
  Owner       = "DataEngineering"
  Purpose     = "Pre-production Testing"
  CostCenter  = "QualityAssurance"
  Compliance  = "HIPAA"
  ManagedBy   = "Terraform"
}