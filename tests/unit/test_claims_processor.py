"""Unit tests for claims processor."""

import pytest
import pandas as pd
import numpy as np
from unittest.mock import Mock, patch
from healthcare_analytics.processors.claims_processor import ClaimsProcessor
from healthcare_analytics.utils.config import Config


@pytest.fixture
def config():
    """Create test configuration."""
    return Config()


@pytest.fixture
def claims_processor(config):
    """Create claims processor instance."""
    return ClaimsProcessor(config)


@pytest.fixture
def sample_claims_data():
    """Create sample claims data for testing."""
    np.random.seed(42)
    n_records = 100

    data = {
        'claim_id': [f"CLM{i:06d}" for i in range(1, n_records + 1)],
        'patient_id': [f"PAT{np.random.randint(1, 50):05d}" for _ in range(n_records)],
        'provider_id': [f"PRV{np.random.randint(1, 10):03d}" for _ in range(n_records)],
        'service_date': pd.date_range('2023-01-01', '2023-12-31', periods=n_records),
        'diagnosis_code': np.random.choice(['E11.9', 'I10', 'Z00.00'], n_records),
        'procedure_code': np.random.choice(['99213', '99214', '99215'], n_records),
        'claim_amount': np.random.gamma(2, 100, n_records).round(2),
        'claim_status': np.random.choice(['PAID', 'PENDING', 'DENIED'], n_records, p=[0.8, 0.15, 0.05])
    }

    return pd.DataFrame(data)


class TestClaimsProcessor:
    """Test cases for ClaimsProcessor class."""

    def test_init(self, config):
        """Test processor initialization."""
        processor = ClaimsProcessor(config)
        assert processor.config == config
        assert 'required_fields' in processor.validation_rules
        assert 'amount_limits' in processor.validation_rules

    def test_extract_claims_data_from_dataframe(self, claims_processor, sample_claims_data):
        """Test extracting claims data from existing DataFrame."""
        # Since the method generates sample data when no path is provided,
        # we'll test the structure of the generated data
        extracted_data = claims_processor.extract_claims_data()

        assert isinstance(extracted_data, pd.DataFrame)
        assert len(extracted_data) > 0
        assert 'claim_id' in extracted_data.columns
        assert 'patient_id' in extracted_data.columns
        assert 'provider_id' in extracted_data.columns
        assert 'claim_amount' in extracted_data.columns

    def test_validate_claims_valid_data(self, claims_processor, sample_claims_data):
        """Test claims validation with valid data."""
        validated_data = claims_processor._validate_claims(sample_claims_data)

        assert 'is_valid' in validated_data.columns
        assert validated_data['is_valid'].all()  # All should be valid

    def test_validate_claims_invalid_amounts(self, claims_processor, sample_claims_data):
        """Test claims validation with invalid amounts."""
        # Add some invalid amounts
        sample_claims_data.loc[0, 'claim_amount'] = -100  # Negative amount
        sample_claims_data.loc[1, 'claim_amount'] = 2000000  # Too high amount

        validated_data = claims_processor._validate_claims(sample_claims_data)

        assert 'is_valid' in validated_data.columns
        assert not validated_data.loc[0, 'is_valid']  # Should be invalid
        assert not validated_data.loc[1, 'is_valid']  # Should be invalid

    def test_enrich_claims(self, claims_processor, sample_claims_data):
        """Test claims enrichment functionality."""
        enriched_data = claims_processor._enrich_claims(sample_claims_data)

        assert 'diagnosis_category' in enriched_data.columns
        assert 'procedure_type' in enriched_data.columns
        assert 'risk_score' in enriched_data.columns

        # Check that diagnosis categories are mapped correctly
        diabetes_rows = enriched_data[enriched_data['diagnosis_code'] == 'E11.9']
        assert all(diabetes_rows['diagnosis_category'] == 'Diabetes')

    def test_calculate_risk_score(self, claims_processor, sample_claims_data):
        """Test risk score calculation."""
        risk_scores = claims_processor._calculate_risk_score(sample_claims_data)

        assert len(risk_scores) == len(sample_claims_data)
        assert risk_scores.min() >= 0
        assert risk_scores.max() <= 10

    def test_engineer_features(self, claims_processor, sample_claims_data):
        """Test feature engineering."""
        sample_claims_data['risk_score'] = np.random.randint(1, 10, len(sample_claims_data))
        engineered_data = claims_processor._engineer_features(sample_claims_data)

        assert 'service_year' in engineered_data.columns
        assert 'service_month' in engineered_data.columns
        assert 'service_quarter' in engineered_data.columns
        assert 'amount_category' in engineered_data.columns
        assert 'provider_volume' in engineered_data.columns
        assert 'patient_frequency' in engineered_data.columns

    def test_transform_claims_data_full_pipeline(self, claims_processor, sample_claims_data):
        """Test full claims transformation pipeline."""
        transformed_data = claims_processor.transform_claims_data(sample_claims_data)

        # Check all expected columns are present
        expected_columns = [
            'claim_id', 'patient_id', 'provider_id', 'service_date',
            'diagnosis_code', 'procedure_code', 'claim_amount', 'claim_status',
            'is_valid', 'diagnosis_category', 'procedure_type', 'risk_score',
            'service_year', 'service_month', 'service_quarter', 'amount_category',
            'provider_volume', 'patient_frequency'
        ]

        for col in expected_columns:
            assert col in transformed_data.columns

    @patch('pandas.DataFrame.to_parquet')
    def test_load_to_warehouse_success(self, mock_to_parquet, claims_processor, sample_claims_data):
        """Test successful loading to warehouse."""
        # Add required columns for loading
        sample_claims_data['is_valid'] = True
        sample_claims_data['risk_score'] = np.random.randint(1, 10, len(sample_claims_data))

        result = claims_processor.load_to_warehouse(sample_claims_data)

        assert result.success
        assert result.records_processed == len(sample_claims_data)
        assert result.execution_time > 0
        mock_to_parquet.assert_called_once()

    @patch('pandas.DataFrame.to_parquet')
    def test_load_to_warehouse_failure(self, mock_to_parquet, claims_processor, sample_claims_data):
        """Test warehouse loading failure handling."""
        # Configure mock to raise exception
        mock_to_parquet.side_effect = Exception("Storage error")

        sample_claims_data['is_valid'] = True
        sample_claims_data['risk_score'] = np.random.randint(1, 10, len(sample_claims_data))

        result = claims_processor.load_to_warehouse(sample_claims_data)

        assert not result.success
        assert result.records_processed == 0
        assert result.error_message == "Storage error"

    def test_generate_summary_stats(self, claims_processor, sample_claims_data):
        """Test summary statistics generation."""
        # Add required columns
        sample_claims_data['is_valid'] = True
        sample_claims_data['diagnosis_category'] = 'Test Category'
        sample_claims_data['risk_score'] = np.random.randint(1, 10, len(sample_claims_data))

        stats = claims_processor._generate_summary_stats(sample_claims_data)

        assert 'total_records' in stats
        assert 'valid_records' in stats
        assert 'total_amount' in stats
        assert 'avg_amount' in stats
        assert 'diagnosis_distribution' in stats
        assert 'risk_score_distribution' in stats

        assert stats['total_records'] == len(sample_claims_data)
        assert stats['valid_records'] == len(sample_claims_data)

    def test_validation_rules_structure(self, claims_processor):
        """Test validation rules are properly structured."""
        rules = claims_processor.validation_rules

        assert 'required_fields' in rules
        assert 'amount_limits' in rules
        assert 'date_validation' in rules
        assert 'code_formats' in rules

        assert isinstance(rules['required_fields'], list)
        assert 'min_amount' in rules['amount_limits']
        assert 'max_amount' in rules['amount_limits']

    def test_missing_required_fields(self, claims_processor):
        """Test validation with missing required fields."""
        # Create data missing required fields
        invalid_data = pd.DataFrame({
            'claim_id': ['CLM001'],
            'patient_id': ['PAT001'],
            # Missing other required fields
        })

        with pytest.raises(ValueError, match="Missing required fields"):
            claims_processor._validate_claims(invalid_data)

    def test_amount_category_assignment(self, claims_processor):
        """Test amount category assignment logic."""
        test_data = pd.DataFrame({
            'claim_id': ['CLM001', 'CLM002', 'CLM003', 'CLM004'],
            'claim_amount': [50, 250, 750, 1500]
        })

        engineered_data = claims_processor._engineer_features(test_data)

        assert engineered_data.loc[0, 'amount_category'] == 'Low'
        assert engineered_data.loc[1, 'amount_category'] == 'Medium'
        assert engineered_data.loc[2, 'amount_category'] == 'High'
        assert engineered_data.loc[3, 'amount_category'] == 'Very High'

    def test_date_feature_engineering(self, claims_processor):
        """Test date-based feature engineering."""
        test_data = pd.DataFrame({
            'service_date': ['2023-03-15', '2023-07-20', '2023-11-10']
        })
        test_data['service_date'] = pd.to_datetime(test_data['service_date'])

        engineered_data = claims_processor._engineer_features(test_data)

        assert engineered_data.loc[0, 'service_year'] == 2023
        assert engineered_data.loc[0, 'service_month'] == 3
        assert engineered_data.loc[0, 'service_quarter'] == 1

        assert engineered_data.loc[1, 'service_quarter'] == 3
        assert engineered_data.loc[2, 'service_quarter'] == 4