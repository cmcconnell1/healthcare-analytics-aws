# Database Module Outputs
# These outputs provide database connection information to other modules and applications

# RDS Instance Information
output "db_instance_id" {
  description = "RDS instance ID"
  value       = aws_db_instance.main.id
}

output "db_instance_endpoint" {
  description = "RDS instance endpoint"
  value       = aws_db_instance.main.endpoint
}

output "db_instance_address" {
  description = "RDS instance hostname"
  value       = aws_db_instance.main.address
}

output "db_instance_port" {
  description = "RDS instance port"
  value       = aws_db_instance.main.port
}

output "db_instance_arn" {
  description = "RDS instance ARN"
  value       = aws_db_instance.main.arn
}

# Database Configuration
output "db_name" {
  description = "Database name"
  value       = aws_db_instance.main.db_name
}

output "db_username" {
  description = "Database master username"
  value       = var.db_username
  sensitive   = true
}

# Security and Encryption
output "db_security_group_id" {
  description = "Security group ID attached to the database"
  value       = var.database_security_group_id
}

output "kms_key_id" {
  description = "KMS key ID used for RDS encryption"
  value       = aws_kms_key.rds.key_id
}

output "kms_key_arn" {
  description = "KMS key ARN used for RDS encryption"
  value       = aws_kms_key.rds.arn
}

# Secrets Manager
output "db_credentials_secret_arn" {
  description = "ARN of the Secrets Manager secret containing database credentials"
  value       = aws_secretsmanager_secret.db_credentials.arn
}

output "db_credentials_secret_name" {
  description = "Name of the Secrets Manager secret containing database credentials"
  value       = aws_secretsmanager_secret.db_credentials.name
}

# Subnet Group
output "db_subnet_group_name" {
  description = "Database subnet group name"
  value       = aws_db_subnet_group.main.name
}

output "db_subnet_group_id" {
  description = "Database subnet group ID"
  value       = aws_db_subnet_group.main.id
}

# Parameter Group
output "db_parameter_group_name" {
  description = "Database parameter group name"
  value       = aws_db_parameter_group.main.name
}

# Read Replica (if created)
output "read_replica_endpoint" {
  description = "Read replica endpoint (if created)"
  value       = var.create_read_replica && var.environment == "prod" ? aws_db_instance.read_replica[0].endpoint : null
}

output "read_replica_id" {
  description = "Read replica instance ID (if created)"
  value       = var.create_read_replica && var.environment == "prod" ? aws_db_instance.read_replica[0].id : null
}

# Monitoring
output "cloudwatch_alarm_cpu_arn" {
  description = "CloudWatch alarm ARN for CPU monitoring"
  value       = aws_cloudwatch_metric_alarm.database_cpu.arn
}

output "cloudwatch_alarm_connections_arn" {
  description = "CloudWatch alarm ARN for connection monitoring"
  value       = aws_cloudwatch_metric_alarm.database_connections.arn
}