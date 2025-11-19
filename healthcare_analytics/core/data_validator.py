"""Data quality validation using Great Expectations for healthcare analytics."""

from typing import Dict, Any, List, Optional
from pathlib import Path
import pandas as pd
import structlog
import great_expectations as gx
from great_expectations.core.batch import BatchRequest
from great_expectations.checkpoint import SimpleCheckpoint
from great_expectations.data_context import BaseDataContext
from great_expectations.exceptions import DataContextError

logger = structlog.get_logger(__name__)


class DataValidator:
    """Validates healthcare data quality using Great Expectations."""

    def __init__(self, context_path: Optional[str] = None):
        """Initialize data validator with Great Expectations context."""
        self.context_path = context_path or "great_expectations"
        self.context: Optional[BaseDataContext] = None
        self._initialize_context()

    def _initialize_context(self) -> None:
        """Initialize Great Expectations data context."""
        try:
            # Try to load existing context
            self.context = gx.get_context(context_root_dir=self.context_path)
            logger.info("Loaded existing Great Expectations context")
        except DataContextError:
            # Create new context if it doesn't exist
            self.context = gx.get_context(
                context_root_dir=self.context_path,
                runtime_environment={"name": "healthcare_analytics"}
            )
            logger.info("Created new Great Expectations context")

    def create_healthcare_expectations(self) -> None:
        """Create expectation suites for healthcare data validation."""
        logger.info("Creating healthcare data expectations")

        # Claims data expectations
        self._create_claims_expectations()

        # Patient data expectations
        self._create_patient_expectations()

        # Provider data expectations
        self._create_provider_expectations()

    def _create_claims_expectations(self) -> None:
        """Create expectations for claims data validation."""
        suite_name = "healthcare_claims"

        # Create or get expectation suite
        try:
            suite = self.context.get_expectation_suite(suite_name)
            logger.info("Loaded existing claims expectation suite")
        except:
            suite = self.context.create_expectation_suite(suite_name)
            logger.info("Created new claims expectation suite")

        # Define expectations for claims data
        expectations = [
            # Required fields
            {
                "expectation_type": "expect_column_to_exist",
                "kwargs": {"column": "claim_id"}
            },
            {
                "expectation_type": "expect_column_to_exist",
                "kwargs": {"column": "patient_id"}
            },
            {
                "expectation_type": "expect_column_to_exist",
                "kwargs": {"column": "provider_id"}
            },
            {
                "expectation_type": "expect_column_to_exist",
                "kwargs": {"column": "service_date"}
            },
            {
                "expectation_type": "expect_column_to_exist",
                "kwargs": {"column": "claim_amount"}
            },

            # Data quality checks
            {
                "expectation_type": "expect_column_values_to_not_be_null",
                "kwargs": {"column": "claim_id"}
            },
            {
                "expectation_type": "expect_column_values_to_be_unique",
                "kwargs": {"column": "claim_id"}
            },
            {
                "expectation_type": "expect_column_values_to_not_be_null",
                "kwargs": {"column": "patient_id"}
            },
            {
                "expectation_type": "expect_column_values_to_not_be_null",
                "kwargs": {"column": "provider_id"}
            },

            # Business rule validations
            {
                "expectation_type": "expect_column_values_to_be_between",
                "kwargs": {
                    "column": "claim_amount",
                    "min_value": 0.01,
                    "max_value": 1000000.00
                }
            },
            {
                "expectation_type": "expect_column_values_to_be_in_set",
                "kwargs": {
                    "column": "claim_status",
                    "value_set": ["PAID", "PENDING", "DENIED", "PROCESSING"]
                }
            },

            # Date validations
            {
                "expectation_type": "expect_column_values_to_be_of_type",
                "kwargs": {
                    "column": "service_date",
                    "type_": "datetime64"
                }
            },
            {
                "expectation_type": "expect_column_values_to_be_between",
                "kwargs": {
                    "column": "service_date",
                    "min_value": "2020-01-01",
                    "max_value": "2030-12-31",
                    "parse_strings_as_datetimes": True
                }
            },

            # Pattern validations
            {
                "expectation_type": "expect_column_values_to_match_regex",
                "kwargs": {
                    "column": "diagnosis_code",
                    "regex": r"^[A-Z]\d{2}(\.\d{1,3})?$"  # ICD-10 format
                }
            },
            {
                "expectation_type": "expect_column_values_to_match_regex",
                "kwargs": {
                    "column": "procedure_code",
                    "regex": r"^\d{5}$"  # CPT code format
                }
            },

            # Statistical validations
            {
                "expectation_type": "expect_column_mean_to_be_between",
                "kwargs": {
                    "column": "claim_amount",
                    "min_value": 50,
                    "max_value": 5000
                }
            },
            {
                "expectation_type": "expect_column_stdev_to_be_between",
                "kwargs": {
                    "column": "claim_amount",
                    "min_value": 10,
                    "max_value": 10000
                }
            }
        ]

        # Add expectations to suite
        for expectation in expectations:
            suite.add_expectation(
                gx.expectations.registry.get_expectation_class_from_expectation_type(
                    expectation["expectation_type"]
                )(**expectation["kwargs"])
            )

        # Save the expectation suite
        self.context.save_expectation_suite(suite)

    def _create_patient_expectations(self) -> None:
        """Create expectations for patient data validation."""
        suite_name = "healthcare_patients"

        try:
            suite = self.context.get_expectation_suite(suite_name)
        except:
            suite = self.context.create_expectation_suite(suite_name)

        expectations = [
            # Required fields
            {
                "expectation_type": "expect_column_to_exist",
                "kwargs": {"column": "patient_id"}
            },
            {
                "expectation_type": "expect_column_values_to_be_unique",
                "kwargs": {"column": "patient_id"}
            },
            {
                "expectation_type": "expect_column_values_to_not_be_null",
                "kwargs": {"column": "patient_id"}
            },

            # Demographics validations
            {
                "expectation_type": "expect_column_values_to_be_in_set",
                "kwargs": {
                    "column": "gender",
                    "value_set": ["M", "F", "U", "O"]
                }
            },
            {
                "expectation_type": "expect_column_values_to_be_between",
                "kwargs": {
                    "column": "age",
                    "min_value": 0,
                    "max_value": 120
                }
            },
            {
                "expectation_type": "expect_column_values_to_be_between",
                "kwargs": {
                    "column": "bmi",
                    "min_value": 10,
                    "max_value": 80
                }
            },

            # Contact information patterns
            {
                "expectation_type": "expect_column_values_to_match_regex",
                "kwargs": {
                    "column": "zip_code",
                    "regex": r"^\d{5}(-\d{4})?$"
                }
            },
            {
                "expectation_type": "expect_column_values_to_match_regex",
                "kwargs": {
                    "column": "phone_number",
                    "regex": r"^(\+?1-?)?(\([0-9]{3}\)|[0-9]{3})[-\s\.]?[0-9]{3}[-\s\.]?[0-9]{4}$"
                }
            }
        ]

        for expectation in expectations:
            suite.add_expectation(
                gx.expectations.registry.get_expectation_class_from_expectation_type(
                    expectation["expectation_type"]
                )(**expectation["kwargs"])
            )

        self.context.save_expectation_suite(suite)

    def _create_provider_expectations(self) -> None:
        """Create expectations for provider data validation."""
        suite_name = "healthcare_providers"

        try:
            suite = self.context.get_expectation_suite(suite_name)
        except:
            suite = self.context.create_expectation_suite(suite_name)

        expectations = [
            # Required fields
            {
                "expectation_type": "expect_column_to_exist",
                "kwargs": {"column": "provider_id"}
            },
            {
                "expectation_type": "expect_column_values_to_be_unique",
                "kwargs": {"column": "provider_id"}
            },
            {
                "expectation_type": "expect_column_values_to_not_be_null",
                "kwargs": {"column": "provider_name"}
            },

            # NPI validation
            {
                "expectation_type": "expect_column_values_to_match_regex",
                "kwargs": {
                    "column": "npi_number",
                    "regex": r"^\d{10}$"
                }
            },

            # Performance metrics
            {
                "expectation_type": "expect_column_values_to_be_between",
                "kwargs": {
                    "column": "payment_rate",
                    "min_value": 0.0,
                    "max_value": 1.0
                }
            }
        ]

        for expectation in expectations:
            suite.add_expectation(
                gx.expectations.registry.get_expectation_class_from_expectation_type(
                    expectation["expectation_type"]
                )(**expectation["kwargs"])
            )

        self.context.save_expectation_suite(suite)

    def validate_dataset(self, dataset_path: str, expectation_suite_name: str) -> Dict[str, Any]:
        """Validate dataset against expectation suite."""
        logger.info("Validating dataset",
                   dataset_path=dataset_path,
                   suite=expectation_suite_name)

        try:
            # Create datasource if it doesn't exist
            datasource_name = "healthcare_datasource"
            try:
                datasource = self.context.get_datasource(datasource_name)
            except:
                datasource = self.context.sources.add_pandas(datasource_name)

            # Create data asset
            asset_name = f"healthcare_data_{expectation_suite_name}"
            try:
                asset = datasource.get_asset(asset_name)
            except:
                if dataset_path.endswith('.csv'):
                    asset = datasource.add_csv_asset(asset_name, filepath_or_buffer=dataset_path)
                elif dataset_path.endswith('.parquet'):
                    asset = datasource.add_parquet_asset(asset_name, filepath_or_buffer=dataset_path)
                else:
                    raise ValueError(f"Unsupported file format: {dataset_path}")

            # Create batch request
            batch_request = asset.build_batch_request()

            # Create checkpoint
            checkpoint_name = f"checkpoint_{expectation_suite_name}"
            checkpoint = SimpleCheckpoint(
                name=checkpoint_name,
                data_context=self.context,
                expectation_suite_name=expectation_suite_name
            )

            # Run validation
            results = checkpoint.run(batch_request=batch_request)

            # Parse results
            validation_result = results.list_validation_results()[0]

            return {
                "success": validation_result.success,
                "evaluated_expectations": validation_result.statistics["evaluated_expectations"],
                "successful_expectations": validation_result.statistics["successful_expectations"],
                "unsuccessful_expectations": validation_result.statistics["unsuccessful_expectations"],
                "success_percent": validation_result.statistics["success_percent"],
                "statistics": validation_result.statistics,
                "results": [
                    {
                        "expectation_type": result.expectation_config.expectation_type,
                        "success": result.success,
                        "result": result.result
                    }
                    for result in validation_result.results
                ]
            }

        except Exception as e:
            logger.error("Dataset validation failed", error=str(e))
            return {
                "success": False,
                "error": str(e),
                "evaluated_expectations": 0,
                "successful_expectations": 0,
                "unsuccessful_expectations": 0
            }

    def generate_data_quality_report(self, dataset_path: str) -> Dict[str, Any]:
        """Generate comprehensive data quality report."""
        logger.info("Generating data quality report", dataset_path=dataset_path)

        # Load data
        if dataset_path.endswith('.csv'):
            df = pd.read_csv(dataset_path)
        elif dataset_path.endswith('.parquet'):
            df = pd.read_parquet(dataset_path)
        else:
            raise ValueError(f"Unsupported file format: {dataset_path}")

        # Basic statistics
        report = {
            "dataset_info": {
                "file_path": dataset_path,
                "total_rows": len(df),
                "total_columns": len(df.columns),
                "memory_usage_mb": df.memory_usage(deep=True).sum() / 1024 / 1024
            },
            "column_info": {},
            "data_quality_issues": [],
            "recommendations": []
        }

        # Analyze each column
        for column in df.columns:
            col_info = {
                "data_type": str(df[column].dtype),
                "null_count": df[column].isnull().sum(),
                "null_percentage": (df[column].isnull().sum() / len(df)) * 100,
                "unique_count": df[column].nunique(),
                "unique_percentage": (df[column].nunique() / len(df)) * 100
            }

            # Add statistical info for numeric columns
            if df[column].dtype in ['int64', 'float64']:
                col_info.update({
                    "min": df[column].min(),
                    "max": df[column].max(),
                    "mean": df[column].mean(),
                    "std": df[column].std(),
                    "outliers": self._detect_outliers(df[column])
                })

            # Add pattern info for string columns
            elif df[column].dtype == 'object':
                col_info.update({
                    "avg_length": df[column].astype(str).str.len().mean(),
                    "top_values": df[column].value_counts().head(5).to_dict()
                })

            report["column_info"][column] = col_info

            # Identify data quality issues
            if col_info["null_percentage"] > 10:
                report["data_quality_issues"].append({
                    "type": "high_null_percentage",
                    "column": column,
                    "percentage": col_info["null_percentage"]
                })

            if col_info["unique_percentage"] > 95 and df[column].dtype == 'object':
                report["data_quality_issues"].append({
                    "type": "potential_identifier",
                    "column": column,
                    "unique_percentage": col_info["unique_percentage"]
                })

        # Generate recommendations
        if len(report["data_quality_issues"]) > 0:
            report["recommendations"].append("Address identified data quality issues before analysis")

        if any(col["null_percentage"] > 5 for col in report["column_info"].values()):
            report["recommendations"].append("Implement data imputation strategies for columns with missing values")

        return report

    def _detect_outliers(self, series: pd.Series) -> int:
        """Detect outliers using IQR method."""
        Q1 = series.quantile(0.25)
        Q3 = series.quantile(0.75)
        IQR = Q3 - Q1
        lower_bound = Q1 - 1.5 * IQR
        upper_bound = Q3 + 1.5 * IQR
        return ((series < lower_bound) | (series > upper_bound)).sum()

    def create_automated_validation_pipeline(self,
                                           datasets: List[Dict[str, str]]) -> Dict[str, Any]:
        """Create automated validation pipeline for multiple datasets."""
        logger.info("Creating automated validation pipeline", datasets_count=len(datasets))

        results = {}
        for dataset_config in datasets:
            dataset_path = dataset_config["path"]
            suite_name = dataset_config["expectation_suite"]

            try:
                validation_result = self.validate_dataset(dataset_path, suite_name)
                results[dataset_path] = validation_result
            except Exception as e:
                logger.error("Validation failed for dataset",
                           dataset=dataset_path, error=str(e))
                results[dataset_path] = {"success": False, "error": str(e)}

        # Summary statistics
        total_datasets = len(results)
        successful_validations = sum(1 for r in results.values() if r.get("success", False))

        summary = {
            "total_datasets": total_datasets,
            "successful_validations": successful_validations,
            "validation_success_rate": (successful_validations / total_datasets) * 100 if total_datasets > 0 else 0,
            "results": results
        }

        logger.info("Automated validation pipeline completed",
                   success_rate=summary["validation_success_rate"])

        return summary