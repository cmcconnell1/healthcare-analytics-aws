# Development Environment Configuration
# This file contains cost-optimized settings for the development environment
# Used for feature development, testing, and experimentation

# Basic Configuration
project_name = "healthcare-analytics"
environment  = "dev"
aws_region   = "us-east-1"

# Network Configuration
vpc_cidr           = "10.0.0.0/16"
availability_zones = ["us-east-1a", "us-east-1b"]  # Only 2 AZs for cost savings

# Management Access (Update with your actual IP ranges)
management_cidr_blocks = [
  "0.0.0.0/0"  # WARNING: Replace with actual office/VPN CIDR blocks
]

# Database Configuration (Cost-optimized for development)
db_instance_class           = "db.t3.micro"
db_allocated_storage       = 20
db_max_allocated_storage   = 50
db_backup_retention_period = 1     # Minimal backup retention
db_deletion_protection     = false # Allow deletion in dev

# Glue Configuration (Minimal resources)
glue_job_worker_type       = "G.1X"
glue_job_number_of_workers = 2
glue_job_timeout          = 30

# Cost Optimization Features
enable_nat_gateway         = false  # Disable NAT Gateway to save costs
enable_detailed_monitoring = false  # Disable detailed monitoring
enable_spot_instances     = true   # Use spot instances where possible
schedule_enabled          = true   # Enable scheduling to stop resources

# S3 Configuration
s3_versioning_enabled = false      # Disable versioning for cost
s3_lifecycle_enabled  = true       # Enable lifecycle to clean up data

# Monitoring Configuration
cloudwatch_log_retention_days = 7   # Short retention for dev
enable_detailed_monitoring    = false

# Security Configuration (Can be relaxed for development)
enable_encryption_at_rest     = true   # Still encrypt data
enable_encryption_in_transit  = true   # Still encrypt transit

# Development-specific Tags
tags = {
  Project     = "HealthcareAnalytics"
  Environment = "dev"
  Owner       = "DataEngineering"
  Purpose     = "Development and Testing"
  CostCenter  = "Development"
  Schedule    = "business-hours-only"  # For automated start/stop
  ManagedBy   = "Terraform"
}