# Security Guide for Healthcare Analytics Pipeline

This document outlines the comprehensive DevSecOps security measures implemented in the Healthcare Analytics AWS Pipeline.

## Overview

The healthcare analytics pipeline implements multi-layered security controls to ensure HIPAA compliance and protect sensitive healthcare data. Our DevSecOps approach integrates security scanning throughout the development lifecycle.

## Security Architecture

### Defense in Depth Strategy
1. **Pre-commit Security Hooks** - Local developer security checks
2. **CI/CD Pipeline Security** - Automated security scanning on every commit
3. **Infrastructure Security** - Terraform and container security validation
4. **Runtime Security** - Monitoring and alerting for production environments

## Security Tools Integration

### Priority 1: Critical Security Tools

#### 1. pip-audit (Dependency Vulnerability Scanning)
- **Purpose**: Replaces Safety with better performance and accuracy
- **Scope**: Python package vulnerabilities and known CVEs
- **Integration**: CI/CD pipeline + pre-commit hooks
- **Configuration**: Fails on HIGH/CRITICAL vulnerabilities

```bash
# Manual execution
pip-audit --desc --format=json

# With uv
uv pip install pip-audit --system
pip-audit --desc
```

#### 2. GitLeaks (Secrets Detection)
- **Purpose**: Prevents secrets from being committed to repository
- **Scope**: AWS keys, database credentials, API tokens, healthcare data
- **Integration**: Pre-commit hooks + CI/CD pipeline
- **Configuration**: Custom rules for healthcare-specific patterns

```bash
# Manual execution
gitleaks detect --config .gitleaks.toml
```

#### 3. Trivy (Container Security)
- **Purpose**: Vulnerability scanning for Docker containers
- **Scope**: OS packages, Python dependencies, container configuration
- **Integration**: Docker build pipeline before ECR push
- **Configuration**: Fails on CRITICAL/HIGH vulnerabilities

```bash
# Manual execution
trivy image healthcare-analytics:latest
```

#### 4. Checkov (Infrastructure as Code Security)
- **Purpose**: Terraform/CloudFormation security policy validation
- **Scope**: AWS resource configurations, security groups, IAM policies
- **Integration**: CI/CD pipeline for infrastructure changes
- **Configuration**: Healthcare-specific compliance checks

```bash
# Manual execution
checkov -d terraform/ --framework terraform
```

### Priority 2: Infrastructure Security Tools

#### 5. tfsec (Terraform Security)
- **Purpose**: AWS-specific Terraform security analysis
- **Scope**: AWS security misconfigurations, compliance violations
- **Integration**: CI/CD pipeline with Terraform workflows
- **Configuration**: Healthcare and HIPAA compliance rules

```bash
# Manual execution
tfsec terraform/
```

#### 6. Hadolint (Dockerfile Security)
- **Purpose**: Dockerfile security and best practices validation
- **Scope**: Container security configurations, optimization
- **Integration**: Docker build pipeline
- **Configuration**: Healthcare container security standards

```bash
# Manual execution
hadolint Dockerfile
```

#### 7. Semgrep (Enhanced SAST)
- **Purpose**: Static application security testing with custom rules
- **Scope**: Code vulnerabilities, healthcare data patterns
- **Integration**: CI/CD pipeline with custom healthcare rules
- **Configuration**: OWASP Top 10 + healthcare-specific patterns

```bash
# Manual execution
semgrep --config=p/security-audit healthcare_analytics/
```

## Healthcare-Specific Security Features

### Custom Privacy Scanner
Location: `scripts/check_healthcare_privacy.py`

Scans for potential HIPAA violations:
- Social Security Numbers (SSN)
- Medical Record Numbers (MRN)
- Patient IDs
- Dates of Birth
- Phone numbers and email addresses
- Healthcare system credentials

```bash
# Manual execution
python scripts/check_healthcare_privacy.py healthcare_analytics/
```

### Healthcare Data Patterns
The GitLeaks configuration includes custom patterns for:
- Patient identifiers
- Healthcare provider credentials
- PHI (Protected Health Information) patterns
- Medical system access tokens

## CI/CD Security Pipeline

### GitHub Actions Workflow
File: `.github/workflows/ci-cd.yml`

#### Security Jobs:
1. **Test Job Security Scanning**:
   - Bandit (Python security linting)
   - pip-audit (dependency scanning)
   - GitLeaks (secrets detection)
   - Semgrep (enhanced SAST)

2. **Terraform Security Job**:
   - Checkov (policy validation)
   - tfsec (AWS security analysis)

3. **Container Security in Build Job**:
   - Hadolint (Dockerfile linting)
   - Trivy (container vulnerability scanning)

#### Security Integration Points:
- **Pull Requests**: Full security scan suite
- **Main Branch**: All security tools + deployment scanning
- **Manual Dispatch**: Environment-specific security validation

### SARIF Integration
Security results are uploaded to GitHub Security tab for:
- Trivy container scans
- Semgrep code analysis
- Checkov infrastructure analysis
- Hadolint Dockerfile analysis

## Pre-commit Hooks

### Automatic Security Checks
File: `.pre-commit-config.yaml`

Pre-commit hooks run locally before each commit:
- **Code Quality**: Black, flake8, mypy
- **Security**: GitLeaks, Bandit, detect-secrets
- **Infrastructure**: Terraform fmt/validate, Hadolint
- **Healthcare**: Custom privacy pattern detection

### Installation and Usage
```bash
# Install dependencies with uv
uv pip install pre-commit --system

# Install pre-commit hooks
pre-commit install

# Run all hooks manually
pre-commit run --all-files

# Skip hooks for emergency commits (not recommended)
git commit --no-verify
```

## Security Configuration Files

### GitLeaks Configuration
File: `.gitleaks.toml`
- Custom healthcare data patterns
- AWS credential detection
- Database connection string patterns
- File and path exclusions for test data

### Secrets Baseline
File: `.secrets.baseline`
- Detect-secrets baseline configuration
- Allowlisted test patterns
- Plugin configurations for various secret types

### YAML Lint Configuration
File: `.yamllint.yml`
- GitHub Actions workflow validation
- Infrastructure configuration validation

## Security Best Practices

### For Developers

1. **Install Pre-commit Hooks**: Always install and use pre-commit hooks
2. **Review Security Alerts**: Address GitHub Security tab alerts promptly
3. **Use Environment Variables**: Never hardcode secrets or credentials
4. **Test Data Hygiene**: Use clearly fake data patterns in tests
5. **Regular Updates**: Keep security tools and dependencies updated

### For Infrastructure

1. **Least Privilege**: IAM roles follow principle of least privilege
2. **Encryption**: All data encrypted in transit and at rest
3. **Network Security**: VPC with private subnets for sensitive resources
4. **Monitoring**: CloudTrail and CloudWatch for security monitoring
5. **Backup Security**: Encrypted backups with retention policies

### For Data Handling

1. **PHI Protection**: No real PHI in development/testing environments
2. **Data Masking**: Use data masking for non-production environments
3. **Access Controls**: Role-based access to healthcare data
4. **Audit Trails**: Comprehensive logging of data access and modifications
5. **Compliance**: Regular HIPAA compliance assessments

## Incident Response

### Security Alert Handling
1. **Immediate**: Fix CRITICAL vulnerabilities within 24 hours
2. **Urgent**: Address HIGH vulnerabilities within 7 days
3. **Important**: Resolve MEDIUM vulnerabilities within 30 days
4. **Monitoring**: Track LOW vulnerabilities for next maintenance cycle

### Breach Response
1. **Detection**: Automated monitoring and alerting systems
2. **Assessment**: Rapid impact assessment for potential PHI exposure
3. **Containment**: Immediate isolation of affected systems
4. **Notification**: HIPAA-compliant breach notification procedures
5. **Recovery**: Validated system restoration and security enhancement

## Compliance and Auditing

### HIPAA Compliance
- Technical safeguards implemented throughout pipeline
- Administrative safeguards for access control
- Physical safeguards for AWS infrastructure
- Regular security assessments and penetration testing

### Audit Trail
- All security tool executions logged
- Code changes tracked with security scan results
- Infrastructure changes with compliance validation
- Data access patterns monitored and logged

## Security Tool Maintenance

### Regular Updates
- Security tool versions updated monthly
- Dependency vulnerability scanning weekly
- Infrastructure security scanning on every deployment
- Security configuration reviews quarterly

### Monitoring and Metrics
- Security scan success/failure rates
- Vulnerability discovery and remediation times
- Security tool performance metrics
- Compliance posture tracking

## Additional Resources

- [HIPAA Security Rule](https://www.hhs.gov/hipaa/for-professionals/security/index.html)
- [AWS HIPAA Compliance](https://aws.amazon.com/compliance/hipaa-compliance/)
- [OWASP Top 10](https://owasp.org/www-project-top-ten/)
- [NIST Cybersecurity Framework](https://www.nist.gov/cyberframework)

## Support and Contact

For security-related questions or incidents:
- **Development Team**: Healthcare Analytics Team
- **Security Team**: Information Security Office
- **Emergency**: 24/7 Security Operations Center