# Healthcare Analytics - Database Module
# This module creates a HIPAA-compliant PostgreSQL RDS instance for healthcare data
# Includes encryption, backup, monitoring, and security configurations

# Random password generation for database master user
# Stored securely in AWS Secrets Manager for production use
resource "random_password" "master_password" {
  length  = 16
  special = true

  # Exclude characters that might cause issues in connection strings
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

# AWS Secrets Manager secret to store database credentials securely
# Essential for HIPAA compliance and security best practices
resource "aws_secretsmanager_secret" "db_credentials" {
  name                    = "${var.project_name}-${var.environment}-db-credentials"
  description             = "Database credentials for healthcare analytics"
  recovery_window_in_days = var.environment == "prod" ? 30 : 0

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-db-secret"
    Environment = var.environment
    Purpose     = "Database credential storage"
    Compliance  = "HIPAA-PHI"
  })
}

# Store the actual database credentials in the secret
resource "aws_secretsmanager_secret_version" "db_credentials" {
  secret_id = aws_secretsmanager_secret.db_credentials.id
  secret_string = jsonencode({
    username = var.db_username
    password = random_password.master_password.result
    engine   = "postgres"
    host     = aws_db_instance.main.endpoint
    port     = 5432
    dbname   = var.db_name
  })
}

# Database subnet group for RDS placement across multiple AZs
# Required for RDS Multi-AZ deployment for high availability
resource "aws_db_subnet_group" "main" {
  name       = "${var.project_name}-${var.environment}-db-subnet-group"
  subnet_ids = var.database_subnet_ids

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-db-subnet-group"
    Environment = var.environment
    Purpose     = "Database subnet isolation"
  })
}

# Database parameter group for PostgreSQL optimization
# Customized for healthcare analytics workloads
resource "aws_db_parameter_group" "main" {
  family = "postgres15"
  name   = "${var.project_name}-${var.environment}-db-params"

  # Enable logging for audit and compliance requirements
  parameter {
    name  = "log_statement"
    value = "all"
  }

  parameter {
    name  = "log_min_duration_statement"
    value = "1000"  # Log queries taking longer than 1 second
  }

  parameter {
    name  = "log_connections"
    value = "1"
  }

  parameter {
    name  = "log_disconnections"
    value = "1"
  }

  # Security parameters
  parameter {
    name  = "ssl"
    value = "1"  # Force SSL connections
  }

  # Performance optimization for analytics workloads
  parameter {
    name  = "shared_preload_libraries"
    value = "pg_stat_statements"
  }

  parameter {
    name  = "max_connections"
    value = var.environment == "prod" ? "200" : "100"
  }

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-db-params"
    Environment = var.environment
    Purpose     = "Database performance and security configuration"
  })
}

# KMS key for RDS encryption at rest
# Required for HIPAA compliance when storing healthcare data
resource "aws_kms_key" "rds" {
  description             = "KMS key for ${var.project_name} ${var.environment} RDS encryption"
  deletion_window_in_days = var.environment == "prod" ? 30 : 7
  enable_key_rotation     = true

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-rds-kms"
    Environment = var.environment
    Purpose     = "RDS encryption key"
    Compliance  = "HIPAA-encryption"
  })
}

# KMS key alias for easier reference
resource "aws_kms_alias" "rds" {
  name          = "alias/${var.project_name}-${var.environment}-rds"
  target_key_id = aws_kms_key.rds.key_id
}

# Main RDS PostgreSQL instance for healthcare analytics
# Configured with security, backup, and monitoring for HIPAA compliance
resource "aws_db_instance" "main" {
  # Instance configuration
  identifier     = "${var.project_name}-${var.environment}-postgres"
  engine         = "postgres"
  engine_version = "15.4"
  instance_class = var.db_instance_class

  # Storage configuration with encryption
  allocated_storage                     = var.db_allocated_storage
  max_allocated_storage                = var.db_max_allocated_storage
  storage_type                         = "gp3"
  storage_encrypted                    = true
  kms_key_id                          = aws_kms_key.rds.arn
  iops                                = var.db_instance_class == "db.t3.micro" ? null : 3000

  # Database configuration
  db_name  = var.db_name
  username = var.db_username
  password = random_password.master_password.result

  # Network and security configuration
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [var.database_security_group_id]
  parameter_group_name   = aws_db_parameter_group.main.name

  # High availability and backup configuration
  multi_az                     = var.environment == "prod" ? true : false
  backup_retention_period      = var.db_backup_retention_period
  backup_window               = "03:00-04:00"  # UTC time
  maintenance_window          = "sun:04:00-sun:05:00"  # UTC time
  auto_minor_version_upgrade   = var.environment != "prod"
  deletion_protection         = var.db_deletion_protection

  # Performance and monitoring
  performance_insights_enabled          = true
  performance_insights_retention_period = var.environment == "prod" ? 731 : 7
  performance_insights_kms_key_id      = aws_kms_key.rds.arn
  monitoring_interval                   = var.enable_detailed_monitoring ? 60 : 0
  monitoring_role_arn                  = var.enable_detailed_monitoring ? aws_iam_role.rds_enhanced_monitoring[0].arn : null

  # Enable CloudWatch Logs exports for audit compliance
  enabled_cloudwatch_logs_exports = ["postgresql"]

  # Snapshot configuration
  final_snapshot_identifier = "${var.project_name}-${var.environment}-final-snapshot-${formatdate("YYYY-MM-DD-hhmm", timestamp())}"
  skip_final_snapshot       = var.environment == "dev"
  copy_tags_to_snapshot     = true

  tags = merge(var.tags, {
    Name         = "${var.project_name}-${var.environment}-postgres"
    Environment  = var.environment
    Purpose      = "Healthcare analytics database"
    Compliance   = "HIPAA-PHI"
    DataType     = "HealthcareData"
    Sensitivity  = "High"
  })

  # Lifecycle management to prevent accidental deletion in production
  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      password,  # Password managed by Secrets Manager rotation
    ]
  }
}

# Enhanced monitoring IAM role (optional, for detailed metrics)
resource "aws_iam_role" "rds_enhanced_monitoring" {
  count = var.enable_detailed_monitoring ? 1 : 0

  name = "${var.project_name}-${var.environment}-rds-enhanced-monitoring"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "monitoring.rds.amazonaws.com"
        }
      }
    ]
  })

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-rds-monitoring-role"
    Environment = var.environment
  })
}

# Attach AWS managed policy for RDS enhanced monitoring
resource "aws_iam_role_policy_attachment" "rds_enhanced_monitoring" {
  count = var.enable_detailed_monitoring ? 1 : 0

  role       = aws_iam_role.rds_enhanced_monitoring[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonRDSEnhancedMonitoringRole"
}

# CloudWatch alarm for high CPU utilization
resource "aws_cloudwatch_metric_alarm" "database_cpu" {
  alarm_name          = "${var.project_name}-${var.environment}-db-high-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "CPUUtilization"
  namespace           = "AWS/RDS"
  period              = "300"
  statistic           = "Average"
  threshold           = "80"
  alarm_description   = "This metric monitors database CPU utilization"
  alarm_actions       = var.sns_topic_arn != null ? [var.sns_topic_arn] : []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.main.id
  }

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-db-cpu-alarm"
    Environment = var.environment
    Purpose     = "Database performance monitoring"
  })
}

# CloudWatch alarm for high database connections
resource "aws_cloudwatch_metric_alarm" "database_connections" {
  alarm_name          = "${var.project_name}-${var.environment}-db-high-connections"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "DatabaseConnections"
  namespace           = "AWS/RDS"
  period              = "300"
  statistic           = "Average"
  threshold           = var.environment == "prod" ? "160" : "80"  # 80% of max connections
  alarm_description   = "This metric monitors database connection count"
  alarm_actions       = var.sns_topic_arn != null ? [var.sns_topic_arn] : []

  dimensions = {
    DBInstanceIdentifier = aws_db_instance.main.id
  }

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-db-connections-alarm"
    Environment = var.environment
    Purpose     = "Database connection monitoring"
  })
}

# Read replica for production environment (optional)
# Provides read scaling and disaster recovery capabilities
resource "aws_db_instance" "read_replica" {
  count = var.create_read_replica && var.environment == "prod" ? 1 : 0

  identifier                = "${var.project_name}-${var.environment}-postgres-replica"
  replicate_source_db      = aws_db_instance.main.id
  instance_class           = var.db_instance_class
  auto_minor_version_upgrade = false

  # Performance Insights for read replica
  performance_insights_enabled = true
  performance_insights_kms_key_id = aws_kms_key.rds.arn

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-postgres-replica"
    Environment = var.environment
    Purpose     = "Read scaling and disaster recovery"
    Compliance  = "HIPAA-PHI"
  })
}