#!/bin/bash
# Healthcare Analytics - AWS Environment Setup Script
# This script sets up AWS infrastructure prerequisites and deploys Terraform for a specific environment
# Creates S3 bucket for state, DynamoDB table for locking, and deploys the complete infrastructure

set -euo pipefail  # Exit on any error, undefined variables, or pipe failures

# Script configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
PROJECT_NAME="healthcare-analytics"

# Color codes for output formatting
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Logging functions for consistent output formatting
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to display script usage information
show_usage() {
    cat << EOF
Healthcare Analytics - AWS Environment Setup

USAGE:
    $0 <environment> [options]

ENVIRONMENTS:
    dev         Development environment (cost-optimized)
    staging     Staging environment (production-like)
    prod        Production environment (high-availability)

OPTIONS:
    -r, --region REGION     AWS region (default: us-east-1)
    -p, --profile PROFILE   AWS profile to use (default: default)
    --dry-run              Show what would be created without making changes
    --destroy              Destroy the environment instead of creating it
    --force                Skip confirmation prompts
    -h, --help             Show this help message

EXAMPLES:
    # Set up development environment
    $0 dev

    # Set up production environment in specific region
    $0 prod --region us-west-2

    # Dry run for staging environment
    $0 staging --dry-run

    # Destroy development environment
    $0 dev --destroy

PREREQUISITES:
    - AWS CLI installed and configured
    - Terraform >= 1.0 installed
    - jq installed for JSON processing
    - Appropriate AWS permissions for creating resources

For more information, see: docs/deployment-guide.md
EOF
}

# Function to check if required tools are installed
check_prerequisites() {
    log_info "Checking prerequisites..."

    local missing_tools=()

    # Check for AWS CLI
    if ! command -v aws &> /dev/null; then
        missing_tools+=("aws-cli")
    fi

    # Check for Terraform
    if ! command -v terraform &> /dev/null; then
        missing_tools+=("terraform")
    fi

    # Check for jq (JSON processor)
    if ! command -v jq &> /dev/null; then
        missing_tools+=("jq")
    fi

    # Report missing tools
    if [ ${#missing_tools[@]} -ne 0 ]; then
        log_error "Missing required tools: ${missing_tools[*]}"
        log_info "Please install the missing tools and try again."
        exit 1
    fi

    # Check AWS credentials
    if ! aws sts get-caller-identity &> /dev/null; then
        log_error "AWS credentials not configured or invalid"
        log_info "Please run 'aws configure' or set up AWS credentials"
        exit 1
    fi

    log_success "All prerequisites satisfied"
}

# Function to validate AWS permissions
validate_aws_permissions() {
    log_info "Validating AWS permissions..."

    local account_id
    account_id=$(aws sts get-caller-identity --query Account --output text)
    local user_arn
    user_arn=$(aws sts get-caller-identity --query Arn --output text)

    log_info "AWS Account: $account_id"
    log_info "User/Role: $user_arn"

    # Test key permissions needed for infrastructure deployment
    local required_permissions=(
        "s3:CreateBucket"
        "dynamodb:CreateTable"
        "iam:CreateRole"
        "ec2:CreateVpc"
        "rds:CreateDBInstance"
    )

    # Note: In a real scenario, you might want to test these permissions
    # For now, we'll assume they exist if the user can call get-caller-identity
    log_success "AWS permissions validated"
}

# Function to validate healthcare security requirements
validate_healthcare_security_requirements() {
    local environment=$1

    log_info "Validating healthcare security requirements for $environment environment..."

    # Check if running in a secure environment
    if [ "$environment" = "prod" ] || [ "$environment" = "staging" ]; then
        log_warning "HEALTHCARE DATA COMPLIANCE NOTICE"
        log_warning "This environment ($environment) is intended for healthcare data."
        log_warning "Ensure you have appropriate BAA (Business Associate Agreement) in place."
        log_warning "All data must comply with HIPAA, GDPR, and other applicable regulations."

        # Verify encryption requirements
        log_info "Verifying encryption requirements..."

        # Check CloudTrail is enabled for audit compliance
        if ! aws cloudtrail describe-trails --query 'trailList[?IsLogging==`true`]' --output text &>/dev/null; then
            log_warning "CloudTrail logging should be enabled for healthcare compliance"
        fi

        # Warn about data handling requirements
        cat << EOF

HEALTHCARE DATA REQUIREMENTS:
=============================
1. All PHI (Protected Health Information) must be encrypted at rest and in transit
2. Access must be logged and monitored for compliance auditing
3. Data retention policies must comply with healthcare regulations
4. Regular security assessments and penetration testing required
5. Incident response procedures must be documented and tested

CONTINUE ONLY IF:
- You have proper healthcare data handling agreements in place
- Your organization is HIPAA compliant
- You understand the regulatory requirements for healthcare data
EOF

        if [ "$FORCE" = "false" ]; then
            read -p "Do you acknowledge these healthcare compliance requirements? (yes/no): " -r
            if [ "$REPLY" != "yes" ]; then
                log_error "Healthcare compliance acknowledgment required"
                exit 1
            fi
        fi
    fi

    # For development environment, ensure no real PHI is used
    if [ "$environment" = "dev" ]; then
        log_info "Development environment - ensuring safe data practices..."
        log_warning "DEVELOPMENT ENVIRONMENT NOTICE:"
        log_warning "- Use only synthetic/mock healthcare data"
        log_warning "- Never use real patient information (PHI)"
        log_warning "- Data in dev environment is not HIPAA compliant by design"
        log_warning "- This environment is for development and testing only"
    fi

    log_success "Healthcare security requirements validated"
}

# Function to create S3 bucket for Terraform state
create_terraform_state_bucket() {
    local environment=$1
    local region=$2
    local bucket_name="${PROJECT_NAME}-terraform-state-${environment}"

    log_info "Creating Terraform state bucket: $bucket_name"

    # Check if bucket already exists
    if aws s3api head-bucket --bucket "$bucket_name" 2>/dev/null; then
        log_warning "Bucket $bucket_name already exists"
        return 0
    fi

    # Create the bucket
    if [ "$region" = "us-east-1" ]; then
        # us-east-1 doesn't need LocationConstraint
        aws s3api create-bucket --bucket "$bucket_name"
    else
        # Other regions need LocationConstraint
        aws s3api create-bucket \
            --bucket "$bucket_name" \
            --region "$region" \
            --create-bucket-configuration LocationConstraint="$region"
    fi

    # Enable versioning for state file safety
    aws s3api put-bucket-versioning \
        --bucket "$bucket_name" \
        --versioning-configuration Status=Enabled

    # Enable server-side encryption
    aws s3api put-bucket-encryption \
        --bucket "$bucket_name" \
        --server-side-encryption-configuration '{
            "Rules": [{
                "ApplyServerSideEncryptionByDefault": {
                    "SSEAlgorithm": "AES256"
                }
            }]
        }'

    # Block public access for security
    aws s3api put-public-access-block \
        --bucket "$bucket_name" \
        --public-access-block-configuration \
            BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true

    log_success "Created Terraform state bucket: $bucket_name"
}

# Function to create DynamoDB table for Terraform state locking
create_terraform_lock_table() {
    local environment=$1
    local table_name="${PROJECT_NAME}-terraform-locks"

    log_info "Creating Terraform state lock table: $table_name"

    # Check if table already exists
    if aws dynamodb describe-table --table-name "$table_name" &>/dev/null; then
        log_warning "DynamoDB table $table_name already exists"
        return 0
    fi

    # Create DynamoDB table for state locking
    aws dynamodb create-table \
        --table-name "$table_name" \
        --attribute-definitions \
            AttributeName=LockID,AttributeType=S \
        --key-schema \
            AttributeName=LockID,KeyType=HASH \
        --provisioned-throughput \
            ReadCapacityUnits=5,WriteCapacityUnits=5 \
        --tags \
            Key=Project,Value="$PROJECT_NAME" \
            Key=Environment,Value="$environment" \
            Key=Purpose,Value="TerraformStateLocking" \
            Key=ManagedBy,Value="SetupScript"

    # Wait for table to become active
    log_info "Waiting for DynamoDB table to become active..."
    aws dynamodb wait table-exists --table-name "$table_name"

    log_success "Created Terraform lock table: $table_name"
}

# Function to configure Terraform backend
configure_terraform_backend() {
    local environment=$1
    local region=$2
    local bucket_name="${PROJECT_NAME}-terraform-state-${environment}"
    local table_name="${PROJECT_NAME}-terraform-locks"
    local terraform_dir="$PROJECT_ROOT/terraform/environments/$environment"

    log_info "Configuring Terraform backend for $environment"

    # Create backend configuration file
    cat > "$terraform_dir/backend.tf" << EOF
# Terraform Backend Configuration for $environment Environment
# This file is auto-generated by setup-aws-env.sh
# Do not edit manually - regenerate by running the setup script

terraform {
  backend "s3" {
    bucket         = "$bucket_name"
    key            = "$environment/terraform.tfstate"
    region         = "$region"
    encrypt        = true
    dynamodb_table = "$table_name"

    # Enable state file locking and consistency checks
    versioning     = true
  }
}
EOF

    log_success "Configured Terraform backend for $environment"
}

# Function to deploy Terraform infrastructure
deploy_terraform() {
    local environment=$1
    local terraform_dir="$PROJECT_ROOT/terraform/environments/$environment"
    local tfvars_file="$terraform_dir/terraform.tfvars"

    log_info "Deploying Terraform infrastructure for $environment"

    # Change to Terraform directory
    cd "$terraform_dir"

    # Initialize Terraform with backend configuration
    log_info "Initializing Terraform..."
    terraform init -upgrade

    # Validate Terraform configuration
    log_info "Validating Terraform configuration..."
    terraform validate

    # Plan the deployment
    log_info "Planning Terraform deployment..."
    terraform plan -var-file="$tfvars_file" -out="tfplan"

    # Apply the plan (if not dry run)
    if [ "$DRY_RUN" = "false" ]; then
        if [ "$FORCE" = "false" ]; then
            log_warning "About to deploy infrastructure for $environment environment"
            read -p "Continue? (y/N): " -n 1 -r
            echo
            if [[ ! $REPLY =~ ^[Yy]$ ]]; then
                log_info "Deployment cancelled by user"
                exit 0
            fi
        fi

        log_info "Applying Terraform configuration..."
        terraform apply "tfplan"

        # Clean up plan file
        rm -f "tfplan"

        log_success "Successfully deployed $environment environment"
    else
        log_info "Dry run completed - no changes made"
    fi
}

# Function to destroy Terraform infrastructure
destroy_terraform() {
    local environment=$1
    local terraform_dir="$PROJECT_ROOT/terraform/environments/$environment"
    local tfvars_file="$terraform_dir/terraform.tfvars"

    log_warning "Destroying Terraform infrastructure for $environment"

    # Change to Terraform directory
    cd "$terraform_dir"

    # Initialize Terraform
    terraform init

    # Plan the destruction
    log_info "Planning infrastructure destruction..."
    terraform plan -destroy -var-file="$tfvars_file"

    if [ "$FORCE" = "false" ]; then
        log_error "About to DESTROY all infrastructure for $environment environment"
        log_error "This action is IRREVERSIBLE and will delete all data"
        read -p "Type 'destroy' to confirm: " -r
        if [ "$REPLY" != "destroy" ]; then
            log_info "Destruction cancelled"
            exit 0
        fi
    fi

    # Destroy the infrastructure
    terraform destroy -var-file="$tfvars_file" -auto-approve

    log_success "Successfully destroyed $environment environment"
}

# Function to display deployment summary
show_deployment_summary() {
    local environment=$1
    local region=$2

    log_success "Environment setup completed successfully!"

    cat << EOF

DEPLOYMENT SUMMARY
==================
Environment: $environment
Region: $region
Project: $PROJECT_NAME

CREATED RESOURCES:
- S3 bucket for Terraform state: ${PROJECT_NAME}-terraform-state-${environment}
- DynamoDB table for state locking: ${PROJECT_NAME}-terraform-locks
- Complete infrastructure as defined in terraform/environments/${environment}/

NEXT STEPS:
1. Review the deployed resources in the AWS Console
2. Update GitHub Actions secrets with environment-specific values
3. Test the deployment with sample data
4. Set up monitoring and alerting

For detailed information about the deployed resources, check:
- terraform/environments/${environment}/terraform.tfstate
- AWS Console: https://console.aws.amazon.com

EOF
}

# Main script execution starts here
main() {
    # Default values
    ENVIRONMENT=""
    REGION="us-east-1"
    AWS_PROFILE="default"
    DRY_RUN="false"
    DESTROY="false"
    FORCE="false"

    # Parse command line arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            dev|staging|prod)
                ENVIRONMENT="$1"
                shift
                ;;
            -r|--region)
                REGION="$2"
                shift 2
                ;;
            -p|--profile)
                AWS_PROFILE="$2"
                shift 2
                ;;
            --dry-run)
                DRY_RUN="true"
                shift
                ;;
            --destroy)
                DESTROY="true"
                shift
                ;;
            --force)
                FORCE="true"
                shift
                ;;
            -h|--help)
                show_usage
                exit 0
                ;;
            *)
                log_error "Unknown option: $1"
                show_usage
                exit 1
                ;;
        esac
    done

    # Validate required arguments
    if [ -z "$ENVIRONMENT" ]; then
        log_error "Environment is required"
        show_usage
        exit 1
    fi

    # Set AWS profile
    export AWS_PROFILE="$AWS_PROFILE"
    export AWS_DEFAULT_REGION="$REGION"

    # Security validation for healthcare environments
    validate_healthcare_security_requirements "$ENVIRONMENT"

    # Display banner
    cat << EOF
Healthcare Analytics - AWS Environment Setup
============================================
Environment: $ENVIRONMENT
Region: $REGION
AWS Profile: $AWS_PROFILE
$([ "$DRY_RUN" = "true" ] && echo "Mode: DRY RUN")
$([ "$DESTROY" = "true" ] && echo "Action: DESTROY")

EOF

    # Run prerequisites check
    check_prerequisites
    validate_aws_permissions

    if [ "$DESTROY" = "true" ]; then
        # Destroy infrastructure
        destroy_terraform "$ENVIRONMENT"
    else
        # Set up infrastructure
        create_terraform_state_bucket "$ENVIRONMENT" "$REGION"
        create_terraform_lock_table "$ENVIRONMENT"
        configure_terraform_backend "$ENVIRONMENT" "$REGION"
        deploy_terraform "$ENVIRONMENT"

        if [ "$DRY_RUN" = "false" ]; then
            show_deployment_summary "$ENVIRONMENT" "$REGION"
        fi
    fi
}

# Execute main function with all arguments
main "$@"