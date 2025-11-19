"""Pipeline manager for orchestrating healthcare data processing workflows."""

from typing import Dict, Any, Optional
from dataclasses import dataclass
from pathlib import Path
import json
import structlog
from healthcare_analytics.processors.sas_migration import SASMigrationProcessor
from healthcare_analytics.processors.claims_processor import ClaimsProcessor
from healthcare_analytics.processors.patient_analytics import PatientAnalyticsProcessor
from healthcare_analytics.aws.glue_manager import GlueManager
from healthcare_analytics.utils.config import Config

logger = structlog.get_logger(__name__)


@dataclass
class PipelineResult:
    """Result of pipeline execution."""
    success: bool
    records_processed: int
    execution_time_seconds: float
    error_message: Optional[str] = None
    metadata: Optional[Dict[str, Any]] = None


class PipelineManager:
    """Manages execution of healthcare data processing pipelines."""

    def __init__(self, config_file: Optional[str] = None):
        """Initialize pipeline manager with configuration and AWS services.

        Sets up the central orchestration component that coordinates:
        - Configuration management across environments
        - AWS Glue integration for distributed processing
        - Healthcare-specific data processors
        """
        # Load environment-specific configuration (dev/staging/prod)
        # Supports JSON config files or environment variable overrides
        self.config = Config(config_file)

        # Initialize AWS Glue manager for distributed ETL operations
        # Handles Spark jobs, data catalog integration, and job scheduling
        self.glue_manager = GlueManager(self.config.aws_config)

        # Initialize all healthcare data processors with shared configuration
        # Each processor handles specific aspects of healthcare data workflow
        self._processors = self._initialize_processors()

    def _initialize_processors(self) -> Dict[str, Any]:
        """Initialize healthcare-specific data processors with shared configuration.

        Creates processor instances for:
        - SAS migration: Converting legacy SAS code to Python equivalents
        - Claims processing: Healthcare claims validation, enrichment, and analysis
        - Patient analytics: Risk scoring, outcome prediction, and care management
        """
        return {
            # Legacy system migration processor for SAS-to-Python conversion
            # Handles PROC FREQ, PROC MEANS, data transformations, and statistical analysis
            "sas_migration": SASMigrationProcessor(self.config),

            # Core healthcare claims processing workflow
            # Validates, enriches, and analyzes healthcare insurance claims data
            "claims_processing": ClaimsProcessor(self.config),

            # Advanced patient analytics and risk stratification
            # Generates insights for care management and population health
            "patient_analytics": PatientAnalyticsProcessor(self.config),
        }

    def run_pipeline(self, pipeline_name: str, **kwargs) -> PipelineResult:
        """Execute a named healthcare data processing pipeline with comprehensive error handling.

        Orchestrates end-to-end pipeline execution including:
        - Input validation and preprocessing
        - Data transformation and enrichment
        - Quality validation and compliance checks
        - Output generation and warehouse loading

        Args:
            pipeline_name: Name of the pipeline to execute
            **kwargs: Pipeline-specific parameters and configuration overrides

        Returns:
            PipelineResult with execution status, metrics, and error details
        """
        # Log pipeline initiation for audit trail and monitoring
        logger.info("Starting pipeline execution",
                   pipeline=pipeline_name,
                   environment=self.config.environment,
                   kwargs_count=len(kwargs))

        try:
            # === PIPELINE ROUTING AND EXECUTION ===
            # Route to appropriate pipeline implementation based on name
            # Each pipeline has specific business logic and data handling requirements

            if pipeline_name == "claims_processing":
                # Execute healthcare claims processing workflow
                # Handles insurance claims validation, enrichment, and analytics
                return self._run_claims_pipeline(**kwargs)

            elif pipeline_name == "sas_migration":
                # Execute SAS-to-Python migration workflow
                # Converts legacy statistical procedures to modern Python equivalents
                return self._run_sas_migration_pipeline(**kwargs)

            elif pipeline_name == "patient_analytics":
                # Execute patient analytics and risk stratification workflow
                # Generates clinical insights and care management recommendations
                return self._run_patient_analytics_pipeline(**kwargs)

            else:
                # Handle invalid pipeline names with descriptive error
                available_pipelines = list(self.list_available_pipelines().keys())
                raise ValueError(f"Unknown pipeline: {pipeline_name}. "
                               f"Available pipelines: {available_pipelines}")

        except Exception as e:
            # === COMPREHENSIVE ERROR HANDLING ===
            # Log detailed error information for troubleshooting and monitoring
            logger.error("Pipeline execution failed",
                        pipeline=pipeline_name,
                        error=str(e),
                        error_type=type(e).__name__,
                        environment=self.config.environment)

            # Return standardized error result for consistent error handling
            return PipelineResult(
                success=False,
                records_processed=0,
                execution_time_seconds=0.0,
                error_message=str(e)
            )

    def _run_claims_pipeline(self, **kwargs) -> PipelineResult:
        """Execute comprehensive healthcare claims processing pipeline.

        Implements the standard ETL workflow for healthcare claims:
        1. Extract: Pull claims data from source systems
        2. Transform: Validate, enrich, and engineer features
        3. Load: Store processed data in analytics warehouse

        This pipeline ensures HIPAA compliance and data quality throughout.
        """
        # Get initialized claims processor with healthcare-specific logic
        processor = self._processors["claims_processing"]

        # === EXTRACTION PHASE ===
        # Extract raw claims data from source systems (files, databases, APIs)
        # Supports multiple data formats and includes error handling for data corruption
        raw_data = processor.extract_claims_data()
        logger.info("Claims extraction completed", raw_records=len(raw_data))

        # === TRANSFORMATION PHASE ===
        # Apply comprehensive data transformation including:
        # - Healthcare code validation (ICD-10, CPT)
        # - Business rule enforcement
        # - Data enrichment with medical categories
        # - Risk scoring and feature engineering
        transformed_data = processor.transform_claims_data(raw_data)
        logger.info("Claims transformation completed",
                   transformed_records=len(transformed_data),
                   transformation_ratio=len(transformed_data)/len(raw_data))

        # === LOADING PHASE ===
        # Load processed data to analytics warehouse with:
        # - Partitioning for query performance
        # - Compression for storage efficiency
        # - Metadata tracking for lineage
        load_result = processor.load_to_warehouse(transformed_data)

        # === PIPELINE RESULT GENERATION ===
        # Create standardized result object for monitoring and reporting
        return PipelineResult(
            success=load_result.success,
            records_processed=load_result.records_processed,
            execution_time_seconds=load_result.execution_time,
            metadata={
                "pipeline_type": "claims_processing",
                "input_records": len(raw_data),
                "output_records": len(transformed_data),
                "data_quality_ratio": len(transformed_data)/len(raw_data)
            }
        )

    def _run_sas_migration_pipeline(self, **kwargs) -> PipelineResult:
        """Execute SAS to Python migration pipeline."""
        processor = self._processors["sas_migration"]

        # Migrate SAS procedures to Python equivalents
        migration_result = processor.migrate_sas_procedures()

        return PipelineResult(
            success=migration_result.success,
            records_processed=migration_result.procedures_migrated,
            execution_time_seconds=migration_result.execution_time,
            metadata={"pipeline_type": "sas_migration", "procedures": migration_result.procedure_names}
        )

    def _run_patient_analytics_pipeline(self, **kwargs) -> PipelineResult:
        """Execute patient analytics pipeline."""
        processor = self._processors["patient_analytics"]

        # Generate patient insights and risk scores
        analytics_result = processor.generate_patient_insights()

        return PipelineResult(
            success=analytics_result.success,
            records_processed=analytics_result.patients_processed,
            execution_time_seconds=analytics_result.execution_time,
            metadata={"pipeline_type": "patient_analytics"}
        )

    def list_available_pipelines(self) -> Dict[str, str]:
        """List all available pipelines with descriptions."""
        return {
            "claims_processing": "Process healthcare claims data with validation and enrichment",
            "sas_migration": "Migrate existing SAS procedures to Python equivalents",
            "patient_analytics": "Generate patient risk scores and healthcare insights"
        }