"""Configuration management for healthcare analytics."""

import os
import json
from typing import Dict, Any, Optional, List
from pathlib import Path
import structlog

logger = structlog.get_logger(__name__)


class Config:
    """Configuration manager for healthcare analytics pipeline."""

    def __init__(self, config_file: Optional[str] = None):
        """Initialize configuration from file or environment variables."""
        self.config_data: Dict[str, Any] = {}
        self._load_default_config()

        if config_file:
            self._load_config_file(config_file)

        self._load_environment_variables()

    def _load_default_config(self) -> None:
        """Load default configuration values."""
        self.config_data = {
            "aws": {
                "region": "us-east-1",
                "glue_role_arn": "",
                "scripts_bucket": "healthcare-glue-scripts",
                "data_bucket": "healthcare-data",
                "temp_bucket": "healthcare-temp",
                "logs_bucket": "healthcare-logs",
                "athena_database": "healthcare_analytics",
                "athena_results_bucket": "healthcare-athena-results",
                "athena_workgroup": "healthcare-analytics-workgroup"
            },
            "database": {
                "type": "postgresql",
                "host": "localhost",
                "port": 5432,
                "database": "healthcare_analytics",
                "username": "postgres",
                "password": "",
                "pool_size": 20,
                "max_overflow": 30,
                "pool_timeout": 30,
                "pool_recycle": 3600,
                "echo": False
            },
            "processing": {
                "n_workers": 4,
                "threads_per_worker": 2,
                "memory_limit": "4GB",
                "chunk_size": 100000,
                "enable_monitoring": True
            },
            "logging": {
                "level": "INFO",
                "format": "json",
                "file_path": "logs/healthcare_analytics.log",
                "max_file_size": "100MB",
                "backup_count": 5
            },
            "data_quality": {
                "enable_validation": True,
                "expectation_suites": [
                    "healthcare_claims",
                    "healthcare_patients",
                    "healthcare_providers"
                ],
                "validation_threshold": 0.95
            },
            "security": {
                "encrypt_at_rest": True,
                "encrypt_in_transit": True,
                "enable_audit_logging": True,
                "data_retention_days": 2555  # 7 years
            },
            "environment": "development"
        }

    def _load_config_file(self, config_file: str) -> None:
        """Load configuration from JSON file."""
        try:
            config_path = Path(config_file)
            if config_path.exists():
                with open(config_path, 'r') as f:
                    file_config = json.load(f)
                self._merge_config(file_config)
                logger.info("Configuration loaded from file", file_path=config_file)
            else:
                logger.warning("Configuration file not found", file_path=config_file)
        except Exception as e:
            logger.error("Failed to load configuration file", file_path=config_file, error=str(e))

    def _load_environment_variables(self) -> None:
        """Load configuration from environment variables with security best practices.

        Supports runtime configuration override for:
        - AWS service integration (buckets, regions, roles)
        - Database connection parameters (host, credentials)
        - Processing optimization settings
        - Environment-specific behavior control

        This pattern enables:
        - Secure credential injection via CI/CD pipelines
        - AWS Secrets Manager integration
        - Kubernetes ConfigMap and Secret mounting
        - Docker container environment configuration
        """
        # === ENVIRONMENT VARIABLE MAPPING CONFIGURATION ===
        # Maps environment variable names to internal configuration structure
        # Each tuple: (environment_var_name, (config_section, config_key))
        env_mappings = {
            # === AWS SERVICE CONFIGURATION ===
            # AWS infrastructure and service connectivity settings
            # These enable multi-region and multi-account deployments
            "AWS_REGION": ("aws", "region"),                                    # Target AWS region
            "AWS_GLUE_ROLE_ARN": ("aws", "glue_role_arn"),                    # IAM role for Glue jobs
            "AWS_SCRIPTS_BUCKET": ("aws", "scripts_bucket"),                  # S3 bucket for ETL scripts
            "AWS_DATA_BUCKET": ("aws", "data_bucket"),                        # S3 bucket for data storage
            "AWS_TEMP_BUCKET": ("aws", "temp_bucket"),                        # S3 bucket for temporary files
            "AWS_LOGS_BUCKET": ("aws", "logs_bucket"),                        # S3 bucket for application logs
            "AWS_ATHENA_DATABASE": ("aws", "athena_database"),                # Athena database for queries
            "AWS_ATHENA_RESULTS_BUCKET": ("aws", "athena_results_bucket"),    # S3 bucket for Athena results
            "AWS_ATHENA_WORKGROUP": ("aws", "athena_workgroup"),              # Athena workgroup for query execution

            # === DATABASE CONNECTION CONFIGURATION ===
            # Healthcare data database connectivity (PostgreSQL)
            # Supports both local development and cloud RDS instances
            "DB_HOST": ("database", "host"),                  # Database server hostname/IP
            "DB_PORT": ("database", "port"),                  # Database server port
            "DB_NAME": ("database", "database"),              # Target database name
            "DB_USERNAME": ("database", "username"),          # Database user account
            "DB_PASSWORD": ("database", "password"),          # Database password (from secrets)

            # === DISTRIBUTED PROCESSING CONFIGURATION ===
            # Dask and distributed computing optimization settings
            # Enables scaling based on environment resources
            "PROCESSING_N_WORKERS": ("processing", "n_workers"),                      # Number of worker processes
            "PROCESSING_THREADS_PER_WORKER": ("processing", "threads_per_worker"),    # Threads per worker
            "PROCESSING_MEMORY_LIMIT": ("processing", "memory_limit"),                # Memory limit per worker
            "PROCESSING_CHUNK_SIZE": ("processing", "chunk_size"),                    # Data chunk size for processing

            # === ENVIRONMENT IDENTIFICATION ===
            # Determines runtime behavior and security policies
            "ENVIRONMENT": ("", "environment"),              # Current environment (dev/staging/prod)

            # === LOGGING AND MONITORING CONFIGURATION ===
            # Application logging and audit trail settings
            "LOG_LEVEL": ("logging", "level"),                # Logging verbosity level
            "LOG_FILE_PATH": ("logging", "file_path")         # Log file location
        }

        # === ENVIRONMENT VARIABLE PROCESSING ===
        # Process each mapped environment variable with type conversion and validation
        for env_var, (section, key) in env_mappings.items():
            # Check if environment variable is set
            value = os.getenv(env_var)

            if value:
                # === CONFIGURATION SECTION MANAGEMENT ===
                if section:
                    # Ensure configuration section exists
                    if section not in self.config_data:
                        self.config_data[section] = {}

                    # === TYPE CONVERSION AND VALIDATION ===
                    # Convert string environment variables to appropriate data types
                    # Handles numeric, boolean, and string configuration values

                    # Convert numeric configuration values
                    numeric_keys = ["port", "pool_size", "max_overflow", "pool_timeout", "pool_recycle",
                                  "n_workers", "threads_per_worker", "chunk_size"]

                    if key in numeric_keys:
                        try:
                            # Convert to integer with validation
                            value = int(value)
                        except ValueError:
                            # Log conversion errors for troubleshooting
                            logger.warning("Invalid numeric value for config",
                                         key=env_var,
                                         value=value,
                                         expected_type="integer")
                            continue  # Skip invalid values

                    # Convert boolean configuration values
                    elif key == "echo":
                        # Support multiple boolean representations
                        value = value.lower() in ['true', '1', 'yes', 'on']

                    # Store processed value in configuration section
                    self.config_data[section][key] = value

                else:
                    # === ROOT-LEVEL CONFIGURATION ===
                    # Handle configuration keys at the root level (no section)
                    self.config_data[key] = value

        # === AUDIT LOGGING ===
        # Log successful environment variable processing for configuration audit
        loaded_vars = [var for var in env_mappings.keys() if os.getenv(var)]
        logger.info("Environment variables loaded into configuration",
                   variables_loaded=len(loaded_vars),
                   environment=self.config_data.get('environment', 'unknown'))

    def _merge_config(self, new_config: Dict[str, Any]) -> None:
        """Merge new configuration into existing configuration."""
        def merge_dict(target: Dict[str, Any], source: Dict[str, Any]) -> None:
            for key, value in source.items():
                if key in target and isinstance(target[key], dict) and isinstance(value, dict):
                    merge_dict(target[key], value)
                else:
                    target[key] = value

        merge_dict(self.config_data, new_config)

    @property
    def aws_config(self) -> Dict[str, Any]:
        """Get AWS configuration section."""
        return self.config_data.get("aws", {})

    @property
    def database_config(self) -> Dict[str, Any]:
        """Get database configuration section."""
        return self.config_data.get("database", {})

    @property
    def processing_config(self) -> Dict[str, Any]:
        """Get processing configuration section."""
        return self.config_data.get("processing", {})

    @property
    def logging_config(self) -> Dict[str, Any]:
        """Get logging configuration section."""
        return self.config_data.get("logging", {})

    @property
    def data_quality_config(self) -> Dict[str, Any]:
        """Get data quality configuration section."""
        return self.config_data.get("data_quality", {})

    @property
    def security_config(self) -> Dict[str, Any]:
        """Get security configuration section."""
        return self.config_data.get("security", {})

    @property
    def environment(self) -> str:
        """Get current environment."""
        return self.config_data.get("environment", "development")

    def get(self, key: str, default: Any = None) -> Any:
        """Get configuration value by key (supports dot notation)."""
        keys = key.split(".")
        value = self.config_data

        for k in keys:
            if isinstance(value, dict) and k in value:
                value = value[k]
            else:
                return default

        return value

    def set(self, key: str, value: Any) -> None:
        """Set configuration value by key (supports dot notation)."""
        keys = key.split(".")
        target = self.config_data

        for k in keys[:-1]:
            if k not in target:
                target[k] = {}
            target = target[k]

        target[keys[-1]] = value

    def to_dict(self) -> Dict[str, Any]:
        """Get complete configuration as dictionary."""
        return self.config_data.copy()

    def save_to_file(self, file_path: str) -> None:
        """Save current configuration to file."""
        try:
            config_path = Path(file_path)
            config_path.parent.mkdir(parents=True, exist_ok=True)

            with open(config_path, 'w') as f:
                json.dump(self.config_data, f, indent=2)

            logger.info("Configuration saved to file", file_path=file_path)
        except Exception as e:
            logger.error("Failed to save configuration file", file_path=file_path, error=str(e))

    def validate_config(self) -> Dict[str, List[str]]:
        """Comprehensive configuration validation for healthcare compliance and operational readiness.

        Performs multi-level validation:
        - Required field completeness for each environment
        - Value range and format validation
        - Security and compliance warnings
        - Healthcare-specific configuration requirements

        Returns:
            Dict with categorized validation results:
            - missing_required: Critical missing configurations
            - invalid_values: Incorrect configuration values
            - warnings: Non-critical issues requiring attention
        """
        # Initialize validation result structure
        errors = {
            "missing_required": [],     # Critical errors that prevent operation
            "invalid_values": [],       # Invalid configuration values
            "warnings": []              # Non-critical issues requiring attention
        }

        # === PRODUCTION ENVIRONMENT VALIDATION ===
        # Strict validation for production healthcare data processing
        if self.environment == "production":
            # AWS infrastructure requirements for production deployment
            # These are critical for HIPAA compliance and data security
            required_aws_keys = ["glue_role_arn", "scripts_bucket", "data_bucket"]
            for key in required_aws_keys:
                if not self.aws_config.get(key):
                    errors["missing_required"].append(f"aws.{key} (required for production)")

            # Production security requirements
            security_config = self.security_config
            if not security_config.get("encrypt_at_rest", True):
                errors["invalid_values"].append("security.encrypt_at_rest must be enabled in production")

            if not security_config.get("enable_audit_logging", True):
                errors["invalid_values"].append("security.enable_audit_logging must be enabled in production")

        # === DATABASE CONNECTION VALIDATION ===
        # Core database connectivity requirements for all environments
        required_db_keys = ["host", "database", "username"]
        for key in required_db_keys:
            if not self.database_config.get(key):
                errors["missing_required"].append(f"database.{key}")

        # === NUMERIC RANGE VALIDATION ===
        # Validate numeric configuration values are within acceptable ranges

        # Database port validation (standard port ranges)
        db_port = self.database_config.get("port", 5432)
        if not (1 <= db_port <= 65535):
            errors["invalid_values"].append("database.port must be between 1 and 65535")

        # Database connection pool validation
        pool_size = self.database_config.get("pool_size", 20)
        if pool_size < 1:
            errors["invalid_values"].append("database.pool_size must be positive")

        # Processing configuration validation
        n_workers = self.processing_config.get("n_workers", 4)
        if n_workers < 1 or n_workers > 100:  # Reasonable worker limits
            errors["invalid_values"].append("processing.n_workers must be between 1 and 100")

        # === ENVIRONMENT-SPECIFIC WARNINGS ===
        # Development environment security warnings
        if self.environment == "development":
            if not self.database_config.get("password"):
                errors["warnings"].append("database.password is empty in development mode")

            if self.security_config.get("encrypt_at_rest", True):
                errors["warnings"].append("encryption may be disabled in development for performance")

        # === HEALTHCARE COMPLIANCE VALIDATION ===
        # HIPAA and healthcare-specific configuration requirements
        if self.environment in ["staging", "production"]:
            # Data retention compliance (healthcare requires 7+ years)
            retention_days = self.security_config.get("data_retention_days", 0)
            min_retention_days = 2555  # 7 years
            if retention_days < min_retention_days:
                errors["missing_required"].append(
                    f"security.data_retention_days must be at least {min_retention_days} days for healthcare compliance"
                )

        return errors

    def is_production(self) -> bool:
        """Check if running in production environment."""
        return self.environment.lower() == "production"

    def is_development(self) -> bool:
        """Check if running in development environment."""
        return self.environment.lower() == "development"