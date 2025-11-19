"""Structured logging configuration for healthcare analytics."""

import sys
import logging
from pathlib import Path
from typing import Optional, Dict, Any
import structlog
from structlog.stdlib import LoggerFactory
from healthcare_analytics.utils.config import Config


def configure_logging(config: Optional[Config] = None) -> None:
    """Configure structured logging for the application."""
    if config is None:
        config = Config()

    log_config = config.logging_config

    # Configure standard library logging
    logging.basicConfig(
        format="%(message)s",
        stream=sys.stdout,
        level=getattr(logging, log_config.get("level", "INFO").upper())
    )

    # Configure structlog
    processors = [
        structlog.stdlib.filter_by_level,
        structlog.stdlib.add_logger_name,
        structlog.stdlib.add_log_level,
        structlog.stdlib.PositionalArgumentsFormatter(),
        structlog.processors.TimeStamper(fmt="iso"),
        structlog.processors.StackInfoRenderer(),
        structlog.processors.format_exc_info,
        structlog.processors.UnicodeDecoder(),
    ]

    # Add healthcare-specific context processors
    processors.extend([
        add_healthcare_context,
        add_environment_context(config.environment),
        add_security_context(config.security_config)
    ])

    # Configure output format
    if log_config.get("format", "json").lower() == "json":
        processors.append(structlog.processors.JSONRenderer())
    else:
        processors.append(structlog.dev.ConsoleRenderer())

    structlog.configure(
        processors=processors,
        wrapper_class=structlog.stdlib.BoundLogger,
        logger_factory=LoggerFactory(),
        cache_logger_on_first_use=True,
    )

    # Configure file logging if specified
    file_path = log_config.get("file_path")
    if file_path:
        setup_file_logging(file_path, log_config)

    # Log configuration completion
    logger = get_logger(__name__)
    logger.info("Logging configured",
               level=log_config.get("level", "INFO"),
               format=log_config.get("format", "json"),
               file_logging=bool(file_path))


def setup_file_logging(file_path: str, log_config: Dict[str, Any]) -> None:
    """Set up file-based logging with rotation."""
    from logging.handlers import RotatingFileHandler

    # Ensure log directory exists
    log_file = Path(file_path)
    log_file.parent.mkdir(parents=True, exist_ok=True)

    # Parse size limit
    max_bytes = parse_size_limit(log_config.get("max_file_size", "100MB"))

    # Create rotating file handler
    file_handler = RotatingFileHandler(
        filename=file_path,
        maxBytes=max_bytes,
        backupCount=log_config.get("backup_count", 5)
    )

    file_handler.setLevel(getattr(logging, log_config.get("level", "INFO").upper()))

    # Add file handler to root logger
    root_logger = logging.getLogger()
    root_logger.addHandler(file_handler)


def parse_size_limit(size_str: str) -> int:
    """Parse size string like '100MB' to bytes."""
    size_str = size_str.upper().strip()

    multipliers = {
        'B': 1,
        'KB': 1024,
        'MB': 1024 ** 2,
        'GB': 1024 ** 3
    }

    for suffix, multiplier in multipliers.items():
        if size_str.endswith(suffix):
            number = float(size_str[:-len(suffix)])
            return int(number * multiplier)

    # Default to bytes if no suffix
    return int(size_str)


def add_healthcare_context(logger, method_name, event_dict):
    """Add healthcare-specific context to log entries."""
    # Add common healthcare analytics context
    event_dict["application"] = "healthcare_analytics"
    event_dict["version"] = "1.0.0"

    # Add compliance context
    if any(key in event_dict for key in ["patient_id", "claim_id", "medical_record"]):
        event_dict["contains_phi"] = True
        event_dict["compliance_required"] = "HIPAA"

    return event_dict


def add_environment_context(environment: str):
    """Create processor to add environment context."""
    def processor(logger, method_name, event_dict):
        event_dict["environment"] = environment
        return event_dict
    return processor


def add_security_context(security_config: Dict[str, Any]):
    """Create processor to add security context."""
    def processor(logger, method_name, event_dict):
        if security_config.get("enable_audit_logging", False):
            event_dict["audit_enabled"] = True

        # Add encryption status for data operations
        if "data_operation" in event_dict:
            event_dict["encryption_at_rest"] = security_config.get("encrypt_at_rest", False)
            event_dict["encryption_in_transit"] = security_config.get("encrypt_in_transit", False)

        return event_dict
    return processor


def get_logger(name: str) -> structlog.BoundLogger:
    """Get a structured logger instance."""
    return structlog.get_logger(name)


def log_performance(operation_name: str):
    """Decorator to log performance metrics for operations."""
    def decorator(func):
        def wrapper(*args, **kwargs):
            logger = get_logger(func.__module__)
            import time

            start_time = time.time()
            logger.info("Operation started", operation=operation_name)

            try:
                result = func(*args, **kwargs)
                execution_time = time.time() - start_time

                logger.info("Operation completed successfully",
                           operation=operation_name,
                           execution_time_seconds=execution_time)

                return result
            except Exception as e:
                execution_time = time.time() - start_time

                logger.error("Operation failed",
                           operation=operation_name,
                           execution_time_seconds=execution_time,
                           error=str(e))

                raise

        return wrapper
    return decorator


def log_data_operation(operation_type: str, data_classification: str = "internal"):
    """Decorator to log data operations with compliance context."""
    def decorator(func):
        def wrapper(*args, **kwargs):
            logger = get_logger(func.__module__)

            # Extract relevant parameters for logging
            log_context = {
                "data_operation": operation_type,
                "data_classification": data_classification,
                "function": func.__name__
            }

            # Add record count if available
            if args and hasattr(args[0], '__len__'):
                log_context["record_count"] = len(args[0])

            logger.info("Data operation initiated", **log_context)

            try:
                result = func(*args, **kwargs)

                # Log result summary
                result_context = log_context.copy()
                if hasattr(result, '__len__'):
                    result_context["result_count"] = len(result)

                logger.info("Data operation completed", **result_context)

                return result
            except Exception as e:
                logger.error("Data operation failed",
                           error=str(e),
                           **log_context)
                raise

        return wrapper
    return decorator


class HealthcareLogger:
    """Specialized logger for healthcare analytics with built-in compliance features."""

    def __init__(self, name: str):
        self.logger = get_logger(name)
        self.name = name

    def log_patient_access(self, patient_id: str, operation: str, user_id: str):
        """Log patient data access for audit purposes."""
        self.logger.info("Patient data accessed",
                        patient_id=self._hash_identifier(patient_id),
                        operation=operation,
                        user_id=user_id,
                        audit_log=True,
                        event_type="patient_access")

    def log_phi_operation(self, operation: str, record_count: int, data_type: str):
        """Log operations involving Protected Health Information (PHI)."""
        self.logger.info("PHI operation performed",
                        operation=operation,
                        record_count=record_count,
                        data_type=data_type,
                        contains_phi=True,
                        audit_log=True,
                        event_type="phi_operation")

    def log_data_export(self, destination: str, record_count: int, data_types: list):
        """Log data export operations."""
        self.logger.info("Data export performed",
                        destination=destination,
                        record_count=record_count,
                        data_types=data_types,
                        audit_log=True,
                        event_type="data_export")

    def log_processing_error(self, error: Exception, context: Dict[str, Any]):
        """Log processing errors with context."""
        self.logger.error("Processing error occurred",
                         error=str(error),
                         error_type=type(error).__name__,
                         context=context,
                         event_type="processing_error")

    def _hash_identifier(self, identifier: str) -> str:
        """Hash patient identifiers for logging while maintaining audit trail."""
        import hashlib
        return hashlib.sha256(identifier.encode()).hexdigest()[:16]

    def info(self, message: str, **kwargs):
        """Standard info logging with healthcare context."""
        self.logger.info(message, **kwargs)

    def error(self, message: str, **kwargs):
        """Standard error logging with healthcare context."""
        self.logger.error(message, **kwargs)

    def warning(self, message: str, **kwargs):
        """Standard warning logging with healthcare context."""
        self.logger.warning(message, **kwargs)

    def debug(self, message: str, **kwargs):
        """Standard debug logging with healthcare context."""
        self.logger.debug(message, **kwargs)