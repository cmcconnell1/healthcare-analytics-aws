# Healthcare Analytics - Networking Module
# This module creates the VPC infrastructure including subnets, gateways, and security groups
# Designed with HIPAA compliance and healthcare data security in mind

# Data source to get the current AWS region information
data "aws_region" "current" {}

# Data source to get available availability zones in the current region
data "aws_availability_zones" "available" {
  state = "available"
}

# Create the main VPC for healthcare analytics infrastructure
# This VPC will contain all healthcare data processing resources
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true  # Required for RDS and other AWS services
  enable_dns_support   = true  # Enable DNS resolution within VPC

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-vpc"
    Environment = var.environment
    Purpose     = "Healthcare data processing network"
  })
}

# Internet Gateway to provide internet access to public subnets
# Used for NAT Gateway and public-facing resources like load balancers
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-igw"
    Environment = var.environment
  })
}

# Public subnets for internet-facing resources (NAT Gateway, ALB, etc.)
# These subnets have direct internet access through the Internet Gateway
resource "aws_subnet" "public" {
  count = length(var.availability_zones)

  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone       = var.availability_zones[count.index]
  map_public_ip_on_launch = true  # Auto-assign public IPs for instances

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-public-${count.index + 1}"
    Environment = var.environment
    Type        = "Public"
    Purpose     = "Internet-facing resources"
  })
}

# Private subnets for application and database resources
# These subnets access the internet through NAT Gateway for security
resource "aws_subnet" "private" {
  count = length(var.availability_zones)

  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, count.index + 10)
  availability_zone = var.availability_zones[count.index]

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-private-${count.index + 1}"
    Environment = var.environment
    Type        = "Private"
    Purpose     = "Application and processing resources"
  })
}

# Database subnets for RDS instances (isolated from application layer)
# Additional isolation for healthcare data storage compliance
resource "aws_subnet" "database" {
  count = length(var.availability_zones)

  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, count.index + 20)
  availability_zone = var.availability_zones[count.index]

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-database-${count.index + 1}"
    Environment = var.environment
    Type        = "Database"
    Purpose     = "Healthcare data storage"
    Compliance  = "HIPAA-PHI"
  })
}

# Elastic IPs for NAT Gateways (static IPs for outbound traffic)
# Provides predictable IP addresses for external service allowlisting
resource "aws_eip" "nat" {
  count = var.enable_nat_gateway ? length(var.availability_zones) : 0

  domain = "vpc"

  depends_on = [aws_internet_gateway.main]

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-nat-eip-${count.index + 1}"
    Environment = var.environment
    Purpose     = "NAT Gateway static IP"
  })
}

# NAT Gateways for private subnet internet access
# Enables secure outbound internet connectivity for private resources
resource "aws_nat_gateway" "main" {
  count = var.enable_nat_gateway ? length(var.availability_zones) : 0

  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-nat-${count.index + 1}"
    Environment = var.environment
    Purpose     = "Private subnet internet access"
  })

  depends_on = [aws_internet_gateway.main]
}

# Route table for public subnets
# Directs traffic to Internet Gateway for public internet access
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  # Route all traffic (0.0.0.0/0) to the Internet Gateway
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-public-rt"
    Environment = var.environment
    Purpose     = "Public subnet routing"
  })
}

# Route tables for private subnets (one per AZ for HA)
# Routes traffic through NAT Gateway for secure internet access
resource "aws_route_table" "private" {
  count = length(var.availability_zones)

  vpc_id = aws_vpc.main.id

  # Route internet traffic through NAT Gateway if enabled
  dynamic "route" {
    for_each = var.enable_nat_gateway ? [1] : []
    content {
      cidr_block     = "0.0.0.0/0"
      nat_gateway_id = aws_nat_gateway.main[count.index].id
    }
  }

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-private-rt-${count.index + 1}"
    Environment = var.environment
    Purpose     = "Private subnet routing"
  })
}

# Route table for database subnets (isolated, no internet access)
# Database subnets are completely isolated for security compliance
resource "aws_route_table" "database" {
  vpc_id = aws_vpc.main.id

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-database-rt"
    Environment = var.environment
    Purpose     = "Database subnet routing (isolated)"
    Compliance  = "HIPAA-PHI"
  })
}

# Associate public subnets with public route table
resource "aws_route_table_association" "public" {
  count = length(aws_subnet.public)

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Associate private subnets with their respective route tables
resource "aws_route_table_association" "private" {
  count = length(aws_subnet.private)

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

# Associate database subnets with database route table
resource "aws_route_table_association" "database" {
  count = length(aws_subnet.database)

  subnet_id      = aws_subnet.database[count.index].id
  route_table_id = aws_route_table.database.id
}

# Security Group for Application Layer (Glue, Lambda, etc.)
# Allows necessary traffic for healthcare data processing applications
resource "aws_security_group" "application" {
  name_prefix = "${var.project_name}-${var.environment}-app-"
  vpc_id      = aws_vpc.main.id

  # Outbound HTTPS traffic for AWS API calls and external services
  egress {
    description = "HTTPS outbound for AWS APIs and external services"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Outbound HTTP traffic (limited use, prefer HTTPS)
  egress {
    description = "HTTP outbound for package downloads"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Database access within VPC
  egress {
    description = "PostgreSQL database access"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-app-sg"
    Environment = var.environment
    Purpose     = "Application layer security"
  })
}

# Security Group for Database Layer (RDS PostgreSQL)
# Restricts access to healthcare database to authorized application resources only
resource "aws_security_group" "database" {
  name_prefix = "${var.project_name}-${var.environment}-db-"
  vpc_id      = aws_vpc.main.id

  # PostgreSQL access from application security group only
  ingress {
    description     = "PostgreSQL access from application layer"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.application.id]
  }

  # PostgreSQL access from management/admin security group
  ingress {
    description     = "PostgreSQL access from management layer"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.management.id]
  }

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-db-sg"
    Environment = var.environment
    Purpose     = "Database security - HIPAA compliant"
    Compliance  = "HIPAA-PHI"
  })
}

# Security Group for Management/Admin Access
# For secure administrative access to healthcare infrastructure
resource "aws_security_group" "management" {
  name_prefix = "${var.project_name}-${var.environment}-mgmt-"
  vpc_id      = aws_vpc.main.id

  # SSH access from specific IP ranges (configure as needed)
  ingress {
    description = "SSH access from authorized networks"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = var.management_cidr_blocks
  }

  # HTTPS outbound for management tools and AWS console
  egress {
    description = "HTTPS outbound for management"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Database access for administrative tasks
  egress {
    description = "PostgreSQL access for administration"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-mgmt-sg"
    Environment = var.environment
    Purpose     = "Management and administrative access"
  })
}

# VPC Flow Logs for security monitoring and compliance
# Captures network traffic metadata for security analysis and HIPAA audit requirements
resource "aws_flow_log" "vpc_flow_log" {
  iam_role_arn    = aws_iam_role.flow_log.arn
  log_destination = aws_cloudwatch_log_group.vpc_flow_log.arn
  traffic_type    = "ALL"
  vpc_id          = aws_vpc.main.id
}

# CloudWatch Log Group for VPC Flow Logs
resource "aws_cloudwatch_log_group" "vpc_flow_log" {
  name              = "/healthcare-analytics/${var.environment}/vpc-flow-logs"
  retention_in_days = var.cloudwatch_log_retention_days

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-vpc-flow-logs"
    Environment = var.environment
    Purpose     = "VPC traffic monitoring and compliance"
    Compliance  = "HIPAA-audit"
  })
}

# IAM Role for VPC Flow Logs
resource "aws_iam_role" "flow_log" {
  name = "${var.project_name}-${var.environment}-vpc-flow-log-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "vpc-flow-logs.amazonaws.com"
        }
      }
    ]
  })

  tags = merge(var.tags, {
    Name        = "${var.project_name}-${var.environment}-vpc-flow-log-role"
    Environment = var.environment
  })
}

# IAM Policy for VPC Flow Logs to write to CloudWatch
resource "aws_iam_role_policy" "flow_log" {
  name = "${var.project_name}-${var.environment}-vpc-flow-log-policy"
  role = aws_iam_role.flow_log.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogGroups",
          "logs:DescribeLogStreams"
        ]
        Effect   = "Allow"
        Resource = "*"
      }
    ]
  })
}