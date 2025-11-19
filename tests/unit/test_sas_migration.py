"""Unit tests for SAS migration processor."""

import pytest
import pandas as pd
import numpy as np
from unittest.mock import Mock, patch
from healthcare_analytics.processors.sas_migration import SASMigrationProcessor, MigrationResult
from healthcare_analytics.utils.config import Config


@pytest.fixture
def config():
    """Create test configuration."""
    return Config()


@pytest.fixture
def sas_processor(config):
    """Create SAS migration processor instance."""
    return SASMigrationProcessor(config)


@pytest.fixture
def sample_data():
    """Create sample data for SAS procedure testing."""
    np.random.seed(42)
    return pd.DataFrame({
        'patient_id': [f'PAT{i:03d}' for i in range(1, 101)],
        'age': np.random.randint(18, 80, 100),
        'diagnosis': np.random.choice(['diabetes', 'hypertension', 'normal'], 100),
        'test_result': np.random.normal(100, 15, 100),
        'treatment_cost': np.random.gamma(2, 1000, 100),
        'outcome': np.random.choice([0, 1], 100, p=[0.7, 0.3])
    })


class TestSASMigrationProcessor:
    """Test cases for SASMigrationProcessor class."""

    def test_init(self, config):
        """Test processor initialization."""
        processor = SASMigrationProcessor(config)
        assert processor.config == config
        assert isinstance(processor.sas_procedures, dict)
        assert 'PROC_FREQ' in processor.sas_procedures

    def test_load_sas_procedures(self, sas_processor):
        """Test SAS procedures loading."""
        procedures = sas_processor.sas_procedures

        expected_procedures = {
            'PROC_FREQ': 'frequency_analysis',
            'PROC_MEANS': 'descriptive_statistics',
            'PROC_UNIVARIATE': 'univariate_analysis',
            'PROC_CORR': 'correlation_analysis',
            'PROC_REG': 'regression_analysis',
            'PROC_LOGISTIC': 'logistic_regression',
            'PROC_SURVIVAL': 'survival_analysis'
        }

        assert procedures == expected_procedures

    def test_migrate_sas_procedures_success(self, sas_processor):
        """Test successful SAS procedure migration."""
        result = sas_processor.migrate_sas_procedures()

        assert isinstance(result, MigrationResult)
        assert result.success
        assert result.procedures_migrated == len(sas_processor.sas_procedures)
        assert len(result.procedure_names) == result.procedures_migrated
        assert result.execution_time > 0

    @patch.object(SASMigrationProcessor, '_migrate_procedure')
    def test_migrate_sas_procedures_failure(self, mock_migrate, sas_processor):
        """Test SAS procedure migration failure handling."""
        # Configure mock to raise exception
        mock_migrate.side_effect = Exception("Migration error")

        result = sas_processor.migrate_sas_procedures()

        assert isinstance(result, MigrationResult)
        assert not result.success
        assert result.error_message == "Migration error"
        assert result.execution_time > 0

    def test_implement_proc_freq(self, sas_processor, sample_data):
        """Test PROC FREQ implementation."""
        freq_impl = sas_processor._implement_proc_freq()

        assert 'function' in freq_impl
        assert 'description' in freq_impl

        # Test the frequency analysis function
        freq_function = freq_impl['function']
        results = freq_function(sample_data, ['diagnosis'])

        assert 'diagnosis' in results
        freq_table = results['diagnosis']
        assert 'percentage' in freq_table.columns
        assert freq_table['percentage'].sum() == pytest.approx(100.0, rel=1e-5)

    def test_implement_proc_means(self, sas_processor, sample_data):
        """Test PROC MEANS implementation."""
        means_impl = sas_processor._implement_proc_means()

        assert 'function' in means_impl
        assert 'description' in means_impl

        # Test the descriptive statistics function
        means_function = means_impl['function']
        results = means_function(sample_data, ['age', 'test_result', 'treatment_cost'])

        # Check standard statistics
        assert 'count' in results.index
        assert 'mean' in results.index
        assert 'std' in results.index
        assert 'min' in results.index
        assert 'max' in results.index

        # Check additional SAS-specific statistics
        assert 'std_err' in results.index
        assert 'cv' in results.index  # Coefficient of variation

    def test_implement_proc_corr(self, sas_processor, sample_data):
        """Test PROC CORR implementation."""
        corr_impl = sas_processor._implement_proc_corr()

        assert 'function' in corr_impl
        assert 'description' in corr_impl

        # Test the correlation analysis function
        corr_function = corr_impl['function']
        results = corr_function(sample_data, ['age', 'test_result', 'treatment_cost'])

        assert 'pearson' in results
        assert 'spearman' in results
        assert 'sample_size' in results

        # Check correlation matrix properties
        pearson_corr = results['pearson']
        assert pearson_corr.shape[0] == pearson_corr.shape[1]  # Square matrix
        assert (pearson_corr.values.diagonal() == 1.0).all()  # Diagonal is 1

    def test_implement_proc_reg(self, sas_processor, sample_data):
        """Test PROC REG implementation."""
        reg_impl = sas_processor._implement_proc_reg()

        assert 'function' in reg_impl
        assert 'description' in reg_impl

        # Test the regression analysis function
        reg_function = reg_impl['function']
        results = reg_function(sample_data, 'treatment_cost', ['age', 'test_result'])

        assert 'coefficients' in results
        assert 'intercept' in results
        assert 'r_squared' in results
        assert 'sample_size' in results

        # Check coefficients structure
        coeffs = results['coefficients']
        assert 'age' in coeffs
        assert 'test_result' in coeffs
        assert isinstance(results['r_squared'], (int, float))

    def test_implement_proc_logistic(self, sas_processor, sample_data):
        """Test PROC LOGISTIC implementation."""
        logistic_impl = sas_processor._implement_proc_logistic()

        assert 'function' in logistic_impl
        assert 'description' in logistic_impl

        # Test the logistic regression function
        logistic_function = logistic_impl['function']
        results = logistic_function(sample_data, 'outcome', ['age', 'test_result'])

        assert 'coefficients' in results
        assert 'intercept' in results
        assert 'auc' in results
        assert 'classification_report' in results
        assert 'sample_size' in results

        # Check AUC is valid (between 0 and 1)
        if results['auc'] is not None:
            assert 0 <= results['auc'] <= 1

    def test_generate_migration_report(self, sas_processor):
        """Test migration report generation."""
        report = sas_processor.generate_migration_report()

        assert 'total_procedures' in report
        assert 'migration_mapping' in report
        assert 'benefits' in report
        assert 'recommended_testing' in report

        assert report['total_procedures'] == len(sas_processor.sas_procedures)
        assert isinstance(report['benefits'], list)
        assert isinstance(report['recommended_testing'], list)

    def test_migrate_procedure_frequency_analysis(self, sas_processor):
        """Test migration of specific procedure - frequency analysis."""
        sas_processor._migrate_procedure('PROC_FREQ', 'frequency_analysis')
        # If no exception is raised, the test passes

    def test_migrate_procedure_descriptive_statistics(self, sas_processor):
        """Test migration of specific procedure - descriptive statistics."""
        sas_processor._migrate_procedure('PROC_MEANS', 'descriptive_statistics')
        # If no exception is raised, the test passes

    def test_migrate_procedure_correlation_analysis(self, sas_processor):
        """Test migration of specific procedure - correlation analysis."""
        sas_processor._migrate_procedure('PROC_CORR', 'correlation_analysis')
        # If no exception is raised, the test passes

    def test_migrate_procedure_regression_analysis(self, sas_processor):
        """Test migration of specific procedure - regression analysis."""
        sas_processor._migrate_procedure('PROC_REG', 'regression_analysis')
        # If no exception is raised, the test passes

    def test_migrate_procedure_logistic_regression(self, sas_processor):
        """Test migration of specific procedure - logistic regression."""
        sas_processor._migrate_procedure('PROC_LOGISTIC', 'logistic_regression')
        # If no exception is raised, the test passes

    def test_frequency_analysis_with_empty_data(self, sas_processor):
        """Test frequency analysis with empty dataset."""
        empty_data = pd.DataFrame({'var1': []})
        freq_impl = sas_processor._implement_proc_freq()
        freq_function = freq_impl['function']

        results = freq_function(empty_data, ['var1'])
        assert 'var1' in results
        assert len(results['var1']) == 0

    def test_frequency_analysis_with_missing_variable(self, sas_processor, sample_data):
        """Test frequency analysis with missing variable."""
        freq_impl = sas_processor._implement_proc_freq()
        freq_function = freq_impl['function']

        results = freq_function(sample_data, ['nonexistent_var'])
        assert 'nonexistent_var' not in results or len(results['nonexistent_var']) == 0

    def test_descriptive_statistics_numeric_only(self, sas_processor, sample_data):
        """Test descriptive statistics with mixed data types."""
        means_impl = sas_processor._implement_proc_means()
        means_function = means_impl['function']

        # Include both numeric and non-numeric columns
        results = means_function(sample_data, ['age', 'diagnosis', 'test_result'])

        # Should only process numeric columns
        assert 'age' in results.columns
        assert 'test_result' in results.columns
        # 'diagnosis' should be excluded as it's not numeric

    def test_correlation_analysis_insufficient_data(self, sas_processor):
        """Test correlation analysis with insufficient data."""
        small_data = pd.DataFrame({
            'var1': [1],
            'var2': [2]
        })

        corr_impl = sas_processor._implement_proc_corr()
        corr_function = corr_impl['function']

        results = corr_function(small_data, ['var1', 'var2'])
        assert 'sample_size' in results
        assert results['sample_size'] == 1

    def test_regression_with_missing_data(self, sas_processor):
        """Test regression analysis with missing data."""
        data_with_nulls = pd.DataFrame({
            'y': [1, 2, None, 4, 5],
            'x1': [1, 2, 3, None, 5],
            'x2': [2, 4, 6, 8, 10]
        })

        reg_impl = sas_processor._implement_proc_reg()
        reg_function = reg_impl['function']

        results = reg_function(data_with_nulls, 'y', ['x1', 'x2'])

        # Should handle missing data by dropping rows with nulls
        assert results['sample_size'] < 5  # Some rows should be dropped

    def test_logistic_regression_edge_cases(self, sas_processor):
        """Test logistic regression with edge cases."""
        # Single class data
        single_class_data = pd.DataFrame({
            'outcome': [1, 1, 1, 1, 1],
            'predictor': [1, 2, 3, 4, 5]
        })

        logistic_impl = sas_processor._implement_proc_logistic()
        logistic_function = logistic_impl['function']

        results = logistic_function(single_class_data, 'outcome', ['predictor'])

        # AUC should be None for single-class problems
        assert results['auc'] is None