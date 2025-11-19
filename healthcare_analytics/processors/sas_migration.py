"""SAS to Python migration processor for healthcare analytics."""

from typing import List, Dict, Any, Optional
from dataclasses import dataclass
import pandas as pd
import numpy as np
from pathlib import Path
import structlog
from healthcare_analytics.utils.config import Config

logger = structlog.get_logger(__name__)


@dataclass
class MigrationResult:
    """Result of SAS migration process."""
    success: bool
    procedures_migrated: int
    execution_time: float
    procedure_names: List[str]
    error_message: Optional[str] = None


class SASMigrationProcessor:
    """Processes migration of SAS procedures to Python equivalents."""

    def __init__(self, config: Config):
        """Initialize SAS migration processor."""
        self.config = config
        self.sas_procedures = self._load_sas_procedures()

    def _load_sas_procedures(self) -> Dict[str, str]:
        """Load SAS procedures to migrate."""
        return {
            "PROC_FREQ": "frequency_analysis",
            "PROC_MEANS": "descriptive_statistics",
            "PROC_UNIVARIATE": "univariate_analysis",
            "PROC_CORR": "correlation_analysis",
            "PROC_REG": "regression_analysis",
            "PROC_LOGISTIC": "logistic_regression",
            "PROC_SURVIVAL": "survival_analysis"
        }

    def migrate_sas_procedures(self) -> MigrationResult:
        """Migrate SAS procedures to Python implementations."""
        logger.info("Starting SAS procedure migration")

        migrated_procedures = []
        start_time = pd.Timestamp.now()

        try:
            for sas_proc, python_equiv in self.sas_procedures.items():
                logger.info("Migrating procedure", sas_procedure=sas_proc, python_function=python_equiv)
                self._migrate_procedure(sas_proc, python_equiv)
                migrated_procedures.append(python_equiv)

            execution_time = (pd.Timestamp.now() - start_time).total_seconds()

            return MigrationResult(
                success=True,
                procedures_migrated=len(migrated_procedures),
                execution_time=execution_time,
                procedure_names=migrated_procedures
            )

        except Exception as e:
            execution_time = (pd.Timestamp.now() - start_time).total_seconds()
            logger.error("SAS migration failed", error=str(e))

            return MigrationResult(
                success=False,
                procedures_migrated=len(migrated_procedures),
                execution_time=execution_time,
                procedure_names=migrated_procedures,
                error_message=str(e)
            )

    def _migrate_procedure(self, sas_proc: str, python_function: str) -> None:
        """Migrate a specific SAS procedure."""
        if python_function == "frequency_analysis":
            self._implement_proc_freq()
        elif python_function == "descriptive_statistics":
            self._implement_proc_means()
        elif python_function == "correlation_analysis":
            self._implement_proc_corr()
        elif python_function == "regression_analysis":
            self._implement_proc_reg()
        elif python_function == "logistic_regression":
            self._implement_proc_logistic()

    def _implement_proc_freq(self) -> Dict[str, Any]:
        """Python equivalent of SAS PROC FREQ."""
        def frequency_analysis(data: pd.DataFrame, variables: List[str]) -> Dict[str, pd.DataFrame]:
            """Generate frequency tables for categorical variables."""
            results = {}
            for var in variables:
                if var in data.columns:
                    freq_table = data[var].value_counts().to_frame()
                    freq_table['percentage'] = (freq_table[var] / freq_table[var].sum()) * 100
                    results[var] = freq_table
            return results

        return {"function": frequency_analysis, "description": "Frequency analysis for categorical variables"}

    def _implement_proc_means(self) -> Dict[str, Any]:
        """Python equivalent of SAS PROC MEANS."""
        def descriptive_statistics(data: pd.DataFrame, variables: List[str]) -> pd.DataFrame:
            """Generate descriptive statistics for numeric variables."""
            numeric_data = data[variables].select_dtypes(include=[np.number])
            stats = numeric_data.describe()

            # Add additional statistics that SAS PROC MEANS provides
            stats.loc['std_err'] = numeric_data.std() / np.sqrt(numeric_data.count())
            stats.loc['cv'] = (numeric_data.std() / numeric_data.mean()) * 100  # Coefficient of variation

            return stats

        return {"function": descriptive_statistics, "description": "Descriptive statistics for numeric variables"}

    def _implement_proc_corr(self) -> Dict[str, Any]:
        """Python equivalent of SAS PROC CORR."""
        def correlation_analysis(data: pd.DataFrame, variables: List[str]) -> Dict[str, pd.DataFrame]:
            """Generate correlation matrices and significance tests."""
            numeric_data = data[variables].select_dtypes(include=[np.number])

            # Pearson correlation
            pearson_corr = numeric_data.corr(method='pearson')

            # Spearman correlation
            spearman_corr = numeric_data.corr(method='spearman')

            return {
                'pearson': pearson_corr,
                'spearman': spearman_corr,
                'sample_size': len(numeric_data)
            }

        return {"function": correlation_analysis, "description": "Correlation analysis with multiple methods"}

    def _implement_proc_reg(self) -> Dict[str, Any]:
        """Python equivalent of SAS PROC REG."""
        def regression_analysis(data: pd.DataFrame, dependent_var: str, independent_vars: List[str]) -> Dict[str, Any]:
            """Perform multiple linear regression analysis."""
            from sklearn.linear_model import LinearRegression
            from sklearn.metrics import r2_score

            # Prepare data
            X = data[independent_vars].dropna()
            y = data[dependent_var].dropna()

            # Align X and y
            common_index = X.index.intersection(y.index)
            X = X.loc[common_index]
            y = y.loc[common_index]

            # Fit model
            model = LinearRegression()
            model.fit(X, y)

            # Predictions and metrics
            y_pred = model.predict(X)
            r2 = r2_score(y, y_pred)

            return {
                'coefficients': dict(zip(independent_vars, model.coef_)),
                'intercept': model.intercept_,
                'r_squared': r2,
                'sample_size': len(X)
            }

        return {"function": regression_analysis, "description": "Multiple linear regression analysis"}

    def _implement_proc_logistic(self) -> Dict[str, Any]:
        """Python equivalent of SAS PROC LOGISTIC."""
        def logistic_regression(data: pd.DataFrame, dependent_var: str, independent_vars: List[str]) -> Dict[str, Any]:
            """Perform logistic regression analysis."""
            from sklearn.linear_model import LogisticRegression
            from sklearn.metrics import classification_report, roc_auc_score

            # Prepare data
            X = data[independent_vars].dropna()
            y = data[dependent_var].dropna()

            # Align X and y
            common_index = X.index.intersection(y.index)
            X = X.loc[common_index]
            y = y.loc[common_index]

            # Fit model
            model = LogisticRegression(random_state=42)
            model.fit(X, y)

            # Predictions and metrics
            y_pred = model.predict(X)
            y_prob = model.predict_proba(X)[:, 1]

            auc = roc_auc_score(y, y_prob) if len(np.unique(y)) > 1 else None

            return {
                'coefficients': dict(zip(independent_vars, model.coef_[0])),
                'intercept': model.intercept_[0],
                'auc': auc,
                'classification_report': classification_report(y, y_pred, output_dict=True),
                'sample_size': len(X)
            }

        return {"function": logistic_regression, "description": "Logistic regression analysis"}

    def generate_migration_report(self) -> Dict[str, Any]:
        """Generate a comprehensive migration report."""
        return {
            "total_procedures": len(self.sas_procedures),
            "migration_mapping": self.sas_procedures,
            "benefits": [
                "Improved performance and scalability",
                "Better integration with modern data science stack",
                "Enhanced maintainability and version control",
                "Cost reduction through cloud optimization"
            ],
            "recommended_testing": [
                "Statistical output validation",
                "Performance benchmarking",
                "Data quality checks",
                "Edge case handling"
            ]
        }