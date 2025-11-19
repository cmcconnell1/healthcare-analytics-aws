# Healthcare Analytics Pipeline

A secure, HIPAA-compliant AWS data analytics pipeline for migrating SAS workflows to Python.

## Table of Contents

- [Quick Start](#quick-start)
- [Documentation](#documentation)
- [Project Structure](#project-structure)
- [Development](#development)
- [Testing](#testing)
- [Deployment](#deployment)
- [License](#license)

## Quick Start

### Prerequisites

- Python 3.11-3.13
- [uv](https://docs.astral.sh/uv/) (recommended) or pip
- Docker and Docker Compose (optional, for local stack)
- AWS CLI (for cloud deployment)
- Terraform 1.0+ (for infrastructure)

### Option A: Local Development with uv

```bash
# Clone repository
git clone https://github.com/your-org/healthcare-analytics-aws.git
cd healthcare-analytics-aws

# Install uv if needed
curl -LsSf https://astral.sh/uv/install.sh | sh

# Run setup script
./scripts/setup-dev.sh

# Or manual setup
uv venv --python 3.13 .venv
source .venv/bin/activate
uv pip install -r requirements.txt
uv pip install -e .

# Run your first pipeline
healthcare-pipeline --help
```

### Option B: Docker Development Stack

```bash
# Start the complete local stack
docker-compose up -d

# Access services:
# - Jupyter Lab: http://localhost:8888 (token: healthcare_dev_token)
# - Grafana: http://localhost:3000 (admin/healthcare_admin)
# - MinIO: http://localhost:9001 (healthcare_minio/healthcare_minio_password)
# - PostgreSQL: localhost:5432 (postgres/healthcare_dev_password)

# Stop the stack
docker-compose down
```

## Documentation

| Document | Description |
|----------|-------------|
| [Training Guide](docs/TRAINING_GUIDE.md) | Comprehensive platform guide, architecture deep-dive, and operational procedures |
| [Architecture Diagrams](docs/architecture-diagrams.md) | Mermaid diagrams showing data flow, security architecture, and multi-environment setup |
| [Security Guide](docs/security.md) | DevSecOps implementation, security tools, and HIPAA compliance measures |
| [Changelog](CHANGELOG.md) | Version history and release notes |

## Project Structure

```
healthcare-analytics-aws/
├── healthcare_analytics/     # Main Python package
│   ├── aws/                  # AWS Glue and Athena managers
│   ├── core/                 # Pipeline manager, data validator
│   ├── database/             # Database connection and repository
│   ├── models/               # Data models
│   ├── processors/           # Claims, SAS migration, patient analytics
│   └── utils/                # Configuration, logging utilities
├── terraform/                # Infrastructure as Code
│   ├── modules/              # Reusable Terraform modules
│   └── environments/         # Dev, staging, prod configurations
├── tests/                    # Unit and integration tests
├── scripts/                  # Setup and deployment scripts
├── docs/                     # Documentation
└── docker/                   # Docker configurations
```

## Development

### Install Dependencies

```bash
source .venv/bin/activate
uv pip install -r requirements.txt
uv pip install -e .
```

### Code Quality

```bash
# Format code
black healthcare_analytics/

# Lint
flake8 healthcare_analytics/

# Type check
mypy healthcare_analytics/

# Security scan
bandit -r healthcare_analytics/
pip-audit --desc
```

### Pre-commit Hooks

```bash
# Install hooks
pre-commit install

# Run all hooks manually
pre-commit run --all-files
```

## Testing

```bash
# Run all tests
pytest

# Run unit tests only
pytest tests/unit/

# Run with coverage
pytest --cov=healthcare_analytics --cov-report=html

# Data validation
healthcare-pipeline validate-data --dataset-path tests/data/sample_claims.csv
```

## Deployment

### AWS Infrastructure

```bash
# Set up AWS environment
./scripts/setup-aws-env.sh dev

# Deploy infrastructure
cd terraform/environments/dev
terraform init
terraform plan -var-file="terraform.tfvars"
terraform apply -var-file="terraform.tfvars"
```

### Docker Build

```bash
docker build -t healthcare-analytics:latest .
```

### CI/CD

The project uses GitHub Actions for automated testing, security scanning, and deployment. See `.github/workflows/ci-cd.yml` for details.

## Key Features

- **SAS to Python Migration**: Automated conversion of PROC FREQ, PROC MEANS, PROC REG, and more
- **Healthcare Analytics**: Claims processing, patient risk scoring, population health insights
- **Data Quality**: Great Expectations integration for validation
- **Distributed Processing**: Dask for large-scale data processing
- **Security**: Multi-layer DevSecOps with GitLeaks, Trivy, Checkov, Semgrep
- **HIPAA Compliance**: Encryption, audit logging, access controls

## Environment Variables

```bash
export AWS_REGION=us-east-1
export DB_HOST=your-postgres-host
export DB_NAME=healthcare_analytics
export DB_USERNAME=your-username
export DB_PASSWORD=your-password
```

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

---

**Note**: This platform handles sensitive healthcare data. Ensure all deployments comply with HIPAA, GDPR, and applicable healthcare data protection regulations.
