# Production Environment Configuration
# This file contains enterprise-grade settings for production healthcare analytics
# Optimized for performance, security, compliance, and high availability

# Basic Configuration
project_name = "healthcare-analytics"
environment  = "prod"
aws_region   = "us-east-1"

# Network Configuration (Production-grade networking)
vpc_cidr           = "10.2.0.0/16"
availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"]  # Multi-AZ for HA

# Management Access (Restricted to authorized networks only)
management_cidr_blocks = [
  "10.0.0.0/8",      # Internal corporate network
  "172.16.0.0/12",   # Secure VPN network
  "192.168.100.0/24" # Operations center network
]

# Database Configuration (Production-grade performance and reliability)
db_instance_class           = "db.r6g.large"   # Memory-optimized for analytics
db_allocated_storage       = 100
db_max_allocated_storage   = 1000              # Auto-scaling up to 1TB
db_backup_retention_period = 30                # 30-day backup retention
db_deletion_protection     = true              # Prevent accidental deletion

# Glue Configuration (High-performance data processing)
glue_job_worker_type       = "G.2X"            # Larger workers for production loads
glue_job_number_of_workers = 10                # Scale for production workloads
glue_job_timeout          = 120                # Longer timeout for large datasets

# High Availability and Performance
enable_nat_gateway         = true              # Required for production
enable_detailed_monitoring = true              # Full monitoring enabled
enable_spot_instances     = false              # On-demand only for reliability
schedule_enabled          = false              # Always available in production

# S3 Configuration (Enterprise data management)
s3_versioning_enabled = true                   # Version control for data
s3_lifecycle_enabled  = true                   # Automated data lifecycle

# Monitoring Configuration (Comprehensive monitoring)
cloudwatch_log_retention_days = 90             # Extended retention for compliance
enable_detailed_monitoring    = true           # Full performance insights

# Security Configuration (Maximum security for healthcare data)
enable_encryption_at_rest     = true           # Required for HIPAA
enable_encryption_in_transit  = true           # Required for HIPAA

# Production-specific Tags (Comprehensive tagging for governance)
tags = {
  Project      = "HealthcareAnalytics"
  Environment  = "prod"
  Owner        = "DataEngineering"
  Purpose      = "Production Healthcare Analytics"
  CostCenter   = "ProductionOps"
  Compliance   = "HIPAA-PHI"
  Criticality  = "High"
  Backup       = "Required"
  Monitoring   = "24x7"
  SLA          = "99.9%"
  DataClass    = "PHI"
  ManagedBy    = "Terraform"
}