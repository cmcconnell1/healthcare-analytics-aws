"""Integration tests for healthcare analytics pipeline."""

import pytest
import pandas as pd
import numpy as np
import tempfile
import os
from pathlib import Path
from unittest.mock import patch, MagicMock
from healthcare_analytics.core.pipeline_manager import PipelineManager
from healthcare_analytics.utils.config import Config
from healthcare_analytics.processors.claims_processor import ClaimsProcessor
from healthcare_analytics.processors.sas_migration import SASMigrationProcessor


@pytest.fixture
def temp_config_file():
    """Create temporary config file for testing."""
    config_data = {
        "aws": {
            "region": "us-east-1",
            "scripts_bucket": "test-bucket",
            "data_bucket": "test-data-bucket"
        },
        "database": {
            "host": "localhost",
            "port": 5432,
            "database": "test_healthcare",
            "username": "test_user",
            "password": "test_pass"
        },
        "environment": "test"
    }

    with tempfile.NamedTemporaryFile(mode='w', suffix='.json', delete=False) as f:
        import json
        json.dump(config_data, f)
        temp_file = f.name

    yield temp_file

    # Cleanup
    os.unlink(temp_file)


@pytest.fixture
def test_config(temp_config_file):
    """Create test configuration."""
    return Config(temp_config_file)


@pytest.fixture
def pipeline_manager(test_config):
    """Create pipeline manager for testing."""
    return PipelineManager(test_config)


@pytest.fixture
def sample_claims_csv():
    """Create sample claims CSV file for testing."""
    np.random.seed(42)
    n_records = 1000

    data = {
        'claim_id': [f"CLM{i:06d}" for i in range(1, n_records + 1)],
        'patient_id': [f"PAT{np.random.randint(1, 200):05d}" for _ in range(n_records)],
        'provider_id': [f"PRV{np.random.randint(1, 50):03d}" for _ in range(n_records)],
        'service_date': pd.date_range('2023-01-01', '2023-12-31', periods=n_records).strftime('%Y-%m-%d'),
        'diagnosis_code': np.random.choice(['E11.9', 'I10', 'Z00.00', 'M79.3', 'K21.9'], n_records),
        'procedure_code': np.random.choice(['99213', '99214', '99215', '99203', '99204'], n_records),
        'claim_amount': np.random.gamma(2, 100, n_records).round(2),
        'claim_status': np.random.choice(['PAID', 'PENDING', 'DENIED'], n_records, p=[0.8, 0.15, 0.05])
    }

    df = pd.DataFrame(data)

    with tempfile.NamedTemporaryFile(mode='w', suffix='.csv', delete=False) as f:
        df.to_csv(f.name, index=False)
        temp_file = f.name

    yield temp_file

    # Cleanup
    os.unlink(temp_file)


class TestPipelineIntegration:
    """Integration tests for the complete pipeline."""

    def test_pipeline_manager_initialization(self, test_config):
        """Test pipeline manager can be initialized with config."""
        manager = PipelineManager(test_config)

        assert manager.config == test_config
        assert hasattr(manager, 'glue_manager')
        assert hasattr(manager, '_processors')

    def test_list_available_pipelines(self, pipeline_manager):
        """Test listing available pipelines."""
        pipelines = pipeline_manager.list_available_pipelines()

        assert isinstance(pipelines, dict)
        assert 'claims_processing' in pipelines
        assert 'sas_migration' in pipelines
        assert 'patient_analytics' in pipelines

        for pipeline_name, description in pipelines.items():
            assert isinstance(description, str)
            assert len(description) > 0

    @patch('healthcare_analytics.processors.claims_processor.ClaimsProcessor.extract_claims_data')
    @patch('healthcare_analytics.processors.claims_processor.ClaimsProcessor.load_to_warehouse')
    def test_claims_processing_pipeline_success(self, mock_load, mock_extract, pipeline_manager):
        """Test successful claims processing pipeline execution."""
        # Setup mocks
        sample_data = pd.DataFrame({
            'claim_id': ['CLM001', 'CLM002'],
            'patient_id': ['PAT001', 'PAT002'],
            'provider_id': ['PRV001', 'PRV001'],
            'service_date': ['2023-01-01', '2023-01-02'],
            'diagnosis_code': ['E11.9', 'I10'],
            'procedure_code': ['99213', '99214'],
            'claim_amount': [150.00, 250.00],
            'claim_status': ['PAID', 'PAID']
        })

        mock_extract.return_value = sample_data

        from healthcare_analytics.processors.claims_processor import LoadResult
        mock_load.return_value = LoadResult(
            success=True,
            records_processed=2,
            execution_time=1.5
        )

        # Execute pipeline
        result = pipeline_manager.run_pipeline('claims_processing')

        # Verify results
        assert result.success
        assert result.records_processed == 2
        assert result.execution_time_seconds == 1.5
        assert result.metadata['pipeline_type'] == 'claims_processing'

        # Verify mocks were called
        mock_extract.assert_called_once()
        mock_load.assert_called_once()

    @patch('healthcare_analytics.processors.sas_migration.SASMigrationProcessor.migrate_sas_procedures')
    def test_sas_migration_pipeline_success(self, mock_migrate, pipeline_manager):
        """Test successful SAS migration pipeline execution."""
        # Setup mock
        from healthcare_analytics.processors.sas_migration import MigrationResult
        mock_migrate.return_value = MigrationResult(
            success=True,
            procedures_migrated=5,
            execution_time=2.0,
            procedure_names=['freq_analysis', 'desc_stats', 'correlation', 'regression', 'logistic']
        )

        # Execute pipeline
        result = pipeline_manager.run_pipeline('sas_migration')

        # Verify results
        assert result.success
        assert result.records_processed == 5
        assert result.execution_time_seconds == 2.0
        assert result.metadata['pipeline_type'] == 'sas_migration'
        assert 'procedures' in result.metadata

        # Verify mock was called
        mock_migrate.assert_called_once()

    @patch('healthcare_analytics.processors.patient_analytics.PatientAnalyticsProcessor.generate_patient_insights')
    def test_patient_analytics_pipeline_success(self, mock_insights, pipeline_manager):
        """Test successful patient analytics pipeline execution."""
        # Setup mock
        from healthcare_analytics.processors.patient_analytics import AnalyticsResult
        mock_insights.return_value = AnalyticsResult(
            success=True,
            patients_processed=100,
            execution_time=3.5,
            insights_generated=15
        )

        # Execute pipeline
        result = pipeline_manager.run_pipeline('patient_analytics')

        # Verify results
        assert result.success
        assert result.records_processed == 100
        assert result.execution_time_seconds == 3.5
        assert result.metadata['pipeline_type'] == 'patient_analytics'

        # Verify mock was called
        mock_insights.assert_called_once()

    def test_unknown_pipeline_error(self, pipeline_manager):
        """Test error handling for unknown pipeline."""
        result = pipeline_manager.run_pipeline('unknown_pipeline')

        assert not result.success
        assert result.records_processed == 0
        assert 'Unknown pipeline' in result.error_message

    @patch('healthcare_analytics.processors.claims_processor.ClaimsProcessor.extract_claims_data')
    def test_claims_processing_pipeline_failure(self, mock_extract, pipeline_manager):
        """Test claims processing pipeline failure handling."""
        # Configure mock to raise exception
        mock_extract.side_effect = Exception("Data extraction failed")

        # Execute pipeline
        result = pipeline_manager.run_pipeline('claims_processing')

        # Verify failure handling
        assert not result.success
        assert result.records_processed == 0
        assert 'Data extraction failed' in result.error_message


class TestEndToEndIntegration:
    """End-to-end integration tests with actual data processing."""

    def test_claims_processor_full_workflow(self, test_config, sample_claims_csv):
        """Test complete claims processing workflow with real data."""
        processor = ClaimsProcessor(test_config)

        # Extract data
        claims_data = processor.extract_claims_data(sample_claims_csv)
        assert len(claims_data) == 1000
        assert 'claim_id' in claims_data.columns

        # Transform data
        transformed_data = processor.transform_claims_data(claims_data)
        assert 'is_valid' in transformed_data.columns
        assert 'risk_score' in transformed_data.columns
        assert 'diagnosis_category' in transformed_data.columns

        # Verify data quality
        assert transformed_data['is_valid'].sum() > 0  # At least some valid records
        assert transformed_data['risk_score'].min() >= 0
        assert transformed_data['risk_score'].max() <= 10

    def test_sas_migration_processor_full_workflow(self, test_config):
        """Test complete SAS migration workflow."""
        processor = SASMigrationProcessor(test_config)

        # Execute migration
        result = processor.migrate_sas_procedures()

        assert result.success
        assert result.procedures_migrated > 0
        assert len(result.procedure_names) == result.procedures_migrated
        assert result.execution_time > 0

        # Generate migration report
        report = processor.generate_migration_report()
        assert 'total_procedures' in report
        assert 'benefits' in report
        assert len(report['benefits']) > 0

    def test_data_validation_workflow(self, test_config, sample_claims_csv):
        """Test data validation workflow with Great Expectations."""
        from healthcare_analytics.core.data_validator import DataValidator

        # Initialize validator
        validator = DataValidator()

        # Create healthcare expectations
        validator.create_healthcare_expectations()

        # Generate data quality report
        report = validator.generate_data_quality_report(sample_claims_csv)

        assert 'dataset_info' in report
        assert 'column_info' in report
        assert report['dataset_info']['total_rows'] == 1000
        assert len(report['column_info']) > 0

    @patch('boto3.client')
    def test_aws_integration_mocked(self, mock_boto_client, test_config):
        """Test AWS integration with mocked services."""
        # Mock AWS clients
        mock_glue_client = MagicMock()
        mock_s3_client = MagicMock()
        mock_boto_client.side_effect = lambda service, **kwargs: {
            'glue': mock_glue_client,
            's3': mock_s3_client
        }[service]

        from healthcare_analytics.aws.glue_manager import GlueManager

        # Test Glue manager initialization
        glue_manager = GlueManager(test_config.aws_config)
        assert glue_manager.region == 'us-east-1'

        # Test creating Glue job (mocked)
        mock_glue_client.create_job.return_value = {'Name': 'test-job'}
        result = glue_manager.create_healthcare_etl_job('test-claims-job')
        assert 'Name' in result

    def test_configuration_loading_and_validation(self, temp_config_file):
        """Test configuration loading and validation."""
        config = Config(temp_config_file)

        # Test configuration access
        assert config.environment == 'test'
        assert config.aws_config['region'] == 'us-east-1'
        assert config.database_config['host'] == 'localhost'

        # Test configuration validation
        validation_results = config.validate_config()
        assert 'missing_required' in validation_results
        assert 'invalid_values' in validation_results
        assert 'warnings' in validation_results

    def test_logging_configuration(self, test_config):
        """Test logging configuration and healthcare-specific features."""
        from healthcare_analytics.utils.logger import configure_logging, HealthcareLogger

        # Configure logging
        configure_logging(test_config)

        # Test healthcare logger
        logger = HealthcareLogger('test.integration')

        # Test logging methods (should not raise exceptions)
        logger.info("Test message")
        logger.log_patient_access("PAT123", "read", "user456")
        logger.log_phi_operation("export", 100, "claims")


class TestErrorHandlingAndRecovery:
    """Test error handling and recovery scenarios."""

    def test_pipeline_partial_failure_recovery(self, pipeline_manager):
        """Test pipeline behavior with partial failures."""
        with patch('healthcare_analytics.processors.claims_processor.ClaimsProcessor.extract_claims_data') as mock_extract:
            with patch('healthcare_analytics.processors.claims_processor.ClaimsProcessor.transform_claims_data') as mock_transform:
                with patch('healthcare_analytics.processors.claims_processor.ClaimsProcessor.load_to_warehouse') as mock_load:

                    # Setup: extract succeeds, transform fails
                    mock_extract.return_value = pd.DataFrame({'claim_id': ['CLM001']})
                    mock_transform.side_effect = Exception("Transform failed")

                    result = pipeline_manager.run_pipeline('claims_processing')

                    assert not result.success
                    assert 'Transform failed' in result.error_message

    def test_resource_cleanup_on_failure(self, test_config):
        """Test that resources are properly cleaned up on failure."""
        from healthcare_analytics.processors.distributed_processor import DistributedProcessor

        processor = DistributedProcessor(test_config)

        # Test that cluster connection is handled properly even on failure
        with patch('dask.distributed.Client') as mock_client:
            mock_client.side_effect = Exception("Connection failed")

            with pytest.raises(Exception):
                processor.connect_to_cluster()

    def test_data_quality_failure_handling(self, test_config):
        """Test handling of data quality validation failures."""
        from healthcare_analytics.core.data_validator import DataValidator

        validator = DataValidator()

        # Test with invalid dataset path
        result = validator.validate_dataset("/nonexistent/path", "healthcare_claims")

        assert not result['success']
        assert 'error' in result