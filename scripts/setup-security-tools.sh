#!/bin/bash

# Healthcare Analytics Security Tools Setup Script
# This script installs and configures all security tools for local development

set -e

echo "Healthcare Analytics Security Tools Setup"
echo "=========================================="

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    echo -e "${GREEN}[OK] $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}[WARN] $1${NC}"
}

print_error() {
    echo -e "${RED}[ERROR] $1${NC}"
}

print_info() {
    echo -e "${BLUE}[INFO] $1${NC}"
}

# Check if uv is installed
if command -v uv &> /dev/null; then
    print_status "uv found - using uv for package management"
    USE_UV=true
else
    print_warning "uv not found - falling back to pip"
    USE_UV=false
fi

# Check if Python is installed
if ! command -v python3 &> /dev/null; then
    print_error "Python 3 is required but not installed"
    exit 1
fi

print_status "Python 3 found"

# Install Python dependencies including security tools
print_info "Installing Python dependencies and security tools..."
if [ "$USE_UV" = true ]; then
    uv pip install -r requirements.txt --system
    uv pip install -e . --system
else
    pip install -r requirements.txt
    pip install -e .
fi
print_status "Python dependencies installed"

# Install pre-commit
print_info "Installing pre-commit hooks..."
pre-commit install
print_status "Pre-commit hooks installed"

# Check if Docker is installed (optional)
if command -v docker &> /dev/null; then
    print_status "Docker found - container security scanning available"
else
    print_warning "Docker not found - container security scanning will be skipped"
fi

# Check if Terraform is installed (optional)
if command -v terraform &> /dev/null; then
    print_status "Terraform found - infrastructure security scanning available"
else
    print_warning "Terraform not found - infrastructure security scanning will be skipped"
fi

# Install additional security tools (optional)
print_info "Installing additional security tools..."

# Try to install GitLeaks
if command -v gitleaks &> /dev/null; then
    print_status "GitLeaks already installed"
else
    print_info "Installing GitLeaks..."
    if [[ "$OSTYPE" == "darwin"* ]]; then
        # macOS
        if command -v brew &> /dev/null; then
            brew install gitleaks
            print_status "GitLeaks installed via Homebrew"
        else
            print_warning "Homebrew not found. Please install GitLeaks manually: https://github.com/gitleaks/gitleaks"
        fi
    elif [[ "$OSTYPE" == "linux-gnu"* ]]; then
        # Linux
        print_info "Please install GitLeaks manually: https://github.com/gitleaks/gitleaks"
    else
        print_warning "Unsupported OS for automatic GitLeaks installation"
    fi
fi

# Try to install Trivy
if command -v trivy &> /dev/null; then
    print_status "Trivy already installed"
else
    print_info "Installing Trivy..."
    if [[ "$OSTYPE" == "darwin"* ]]; then
        # macOS
        if command -v brew &> /dev/null; then
            brew install trivy
            print_status "Trivy installed via Homebrew"
        else
            print_warning "Homebrew not found. Please install Trivy manually: https://trivy.dev/"
        fi
    elif [[ "$OSTYPE" == "linux-gnu"* ]]; then
        # Linux
        print_info "Please install Trivy manually: https://trivy.dev/"
    else
        print_warning "Unsupported OS for automatic Trivy installation"
    fi
fi

# Create initial secrets baseline
if [ ! -f ".secrets.baseline" ]; then
    print_info "Creating initial secrets baseline..."
    detect-secrets scan --baseline .secrets.baseline
    print_status "Secrets baseline created"
else
    print_status "Secrets baseline already exists"
fi

# Run initial security scan
print_info "Running initial security scan..."

echo ""
echo "Running security tools..."
echo "========================="

# Run GitLeaks if available
if command -v gitleaks &> /dev/null; then
    echo "Running GitLeaks scan..."
    if gitleaks detect --config .gitleaks.toml --no-git; then
        print_status "GitLeaks scan passed"
    else
        print_error "GitLeaks scan found potential secrets"
    fi
else
    print_warning "Skipping GitLeaks scan (not installed)"
fi

# Run pip-audit
echo "Running pip-audit scan..."
if pip-audit --desc; then
    print_status "pip-audit scan passed"
else
    print_warning "pip-audit found vulnerabilities"
fi

# Run Bandit
echo "Running Bandit security scan..."
if bandit -r healthcare_analytics/ -f json -o bandit-report.json; then
    print_status "Bandit scan passed"
else
    print_warning "Bandit found security issues"
fi

# Run healthcare privacy check
echo "Running healthcare privacy check..."
if python scripts/check_healthcare_privacy.py healthcare_analytics/; then
    print_status "Healthcare privacy check passed"
else
    print_warning "Healthcare privacy check found issues"
fi

# Run Docker security scan if Docker is available
if command -v docker &> /dev/null && command -v trivy &> /dev/null; then
    echo "Testing Docker build and security scan..."
    if docker build -t healthcare-analytics-test . > /dev/null 2>&1; then
        if trivy image healthcare-analytics-test; then
            print_status "Container security scan passed"
        else
            print_warning "Container security scan found vulnerabilities"
        fi
        docker rmi healthcare-analytics-test > /dev/null 2>&1
    else
        print_warning "Docker build failed"
    fi
else
    print_warning "Skipping container security scan (Docker or Trivy not available)"
fi

echo ""
echo "Setup Summary"
echo "============="
print_status "Python dependencies installed"
print_status "Pre-commit hooks configured"
print_status "Security tools configured"
print_info "Initial security scan completed"

echo ""
echo "Next Steps"
echo "=========="
echo "1. Review any security warnings above"
echo "2. Run 'pre-commit run --all-files' to test all hooks"
echo "3. Read docs/security.md for detailed security documentation"
echo "4. Configure GitHub secrets for CI/CD pipeline:"
echo "   - AWS_ACCESS_KEY_ID"
echo "   - AWS_SECRET_ACCESS_KEY"
echo "   - ECR_REGISTRY"
echo "   - SEMGREP_APP_TOKEN (optional)"
echo "   - SLACK_WEBHOOK_URL (optional)"

echo ""
print_status "Security tools setup complete!"
echo "Your healthcare analytics pipeline is now secured with DevSecOps best practices."
