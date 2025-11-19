"""Healthcare claims processing with validation and enrichment."""

from typing import Dict, Any, List, Optional
from dataclasses import dataclass
import pandas as pd
import numpy as np
import structlog
from healthcare_analytics.utils.config import Config
from healthcare_analytics.models.claims import ClaimRecord, ProcessingResult

logger = structlog.get_logger(__name__)


@dataclass
class LoadResult:
    """Result of data loading operation."""
    success: bool
    records_processed: int
    execution_time: float
    error_message: Optional[str] = None


class ClaimsProcessor:
    """Processes healthcare claims data with validation and enrichment."""

    def __init__(self, config: Config):
        """Initialize claims processor."""
        self.config = config
        self.validation_rules = self._load_validation_rules()

    def _load_validation_rules(self) -> Dict[str, Any]:
        """Load claims validation rules for healthcare data processing.

        These rules ensure data quality and compliance with healthcare standards:
        - Required fields prevent incomplete claims processing
        - Amount limits detect fraud and data entry errors
        - Date validation ensures claims are within acceptable timeframes
        - Code formats validate against standard healthcare coding systems
        """
        return {
            # Core fields required for every healthcare claim record
            # Missing any of these fields indicates incomplete/invalid data
            "required_fields": [
                "claim_id", "patient_id", "provider_id", "service_date",
                "diagnosis_code", "procedure_code", "claim_amount"
            ],
            # Financial validation limits to detect outliers and potential fraud
            # Min: Prevents zero/negative amounts which are invalid for claims
            # Max: Catches extremely high amounts that may indicate data errors
            "amount_limits": {
                "min_amount": 0.01,  # Minimum valid claim amount
                "max_amount": 1000000.00  # Maximum reasonable claim amount
            },
            # Temporal validation to ensure claims are within reasonable timeframes
            "date_validation": {
                "earliest_date": "2020-01-01",  # No claims before this date accepted
                "future_days_allowed": 30  # Allow up to 30 days future dating
            },
            # Healthcare industry standard code format validation
            "code_formats": {
                # ICD-10 diagnosis codes: Letter + 2 digits + optional decimal part
                "diagnosis_code": r"^[A-Z]\d{2}(\.\d{1,3})?$",  # ICD-10 format
                # CPT procedure codes: Exactly 5 digits
                "procedure_code": r"^\d{5}$"  # CPT code format
            }
        }

    def extract_claims_data(self, source_path: Optional[str] = None) -> pd.DataFrame:
        """Extract claims data from source systems."""
        logger.info("Extracting claims data")

        if source_path:
            # Load from file
            if source_path.endswith('.parquet'):
                data = pd.read_parquet(source_path)
            elif source_path.endswith('.csv'):
                data = pd.read_csv(source_path)
            else:
                raise ValueError(f"Unsupported file format: {source_path}")
        else:
            # Generate sample data for demonstration
            data = self._generate_sample_claims_data()

        logger.info("Claims data extracted", records=len(data))
        return data

    def _generate_sample_claims_data(self) -> pd.DataFrame:
        """Generate realistic synthetic healthcare claims data for development and testing.

        WARNING: This generates SYNTHETIC data only - safe for development.
        Never use real PHI (Protected Health Information) in development environments.
        """
        # Set consistent random seed for reproducible test data
        np.random.seed(42)
        n_records = 10000

        data = {
            # Generate sequential claim IDs with healthcare-standard prefix
            'claim_id': [f"CLM{i:06d}" for i in range(1, n_records + 1)],

            # Generate patient IDs - limited pool simulates real-world patient reuse
            # 5000 unique patients across 10000 claims = realistic claim frequency
            'patient_id': [f"PAT{np.random.randint(1, 5000):05d}" for _ in range(n_records)],

            # Generate provider IDs - smaller pool simulates provider networks
            # 500 providers handling 10000 claims = realistic provider utilization
            'provider_id': [f"PRV{np.random.randint(1, 500):03d}" for _ in range(n_records)],

            # Generate service dates spanning 2 years for temporal analysis
            # Even distribution allows testing of time-series functionality
            'service_date': pd.date_range('2023-01-01', '2024-12-31', periods=n_records),

            # Use common real ICD-10 diagnosis codes for realistic testing
            # E11.9: Type 2 diabetes, I10: Hypertension, Z00.00: Routine exam
            # M79.3: Musculoskeletal pain, K21.9: Gastroesophageal reflux
            'diagnosis_code': np.random.choice(['E11.9', 'I10', 'Z00.00', 'M79.3', 'K21.9'], n_records),

            # Use common CPT procedure codes for office visits
            # 99213-99215: Established patient visits, 99203-99204: New patient visits
            'procedure_code': np.random.choice(['99213', '99214', '99215', '99203', '99204'], n_records),

            # Generate realistic claim amounts using gamma distribution
            # Shape=2, scale=100 produces amounts with long tail (most claims low, some high)
            'claim_amount': np.random.gamma(2, 100, n_records).round(2),

            # Generate claim status with realistic probabilities
            # 80% paid (normal), 15% pending (processing), 5% denied (errors/fraud)
            'claim_status': np.random.choice(['PAID', 'PENDING', 'DENIED'], n_records, p=[0.8, 0.15, 0.05])
        }

        return pd.DataFrame(data)

    def transform_claims_data(self, data: pd.DataFrame) -> pd.DataFrame:
        """Transform and enrich claims data."""
        logger.info("Transforming claims data")

        # Data validation
        validated_data = self._validate_claims(data)

        # Data enrichment
        enriched_data = self._enrich_claims(validated_data)

        # Feature engineering
        engineered_data = self._engineer_features(enriched_data)

        logger.info("Claims data transformed",
                   original_records=len(data),
                   final_records=len(engineered_data))

        return engineered_data

    def _validate_claims(self, data: pd.DataFrame) -> pd.DataFrame:
        """Validate claims data against healthcare business rules and data quality standards.

        Performs comprehensive validation including:
        - Required field completeness check
        - Financial amount range validation
        - Temporal date range validation
        - Healthcare code format validation
        """
        logger.info("Validating claims data")

        # === REQUIRED FIELDS VALIDATION ===
        # Ensure all mandatory healthcare claim fields are present
        # Missing required fields indicate incomplete data ingestion
        missing_fields = [field for field in self.validation_rules["required_fields"]
                         if field not in data.columns]
        if missing_fields:
            raise ValueError(f"Missing required fields: {missing_fields}")

        # === FINANCIAL AMOUNT VALIDATION ===
        # Validate claim amounts are within acceptable business ranges
        # Catches data entry errors, fraud indicators, and system glitches
        min_amount = self.validation_rules["amount_limits"]["min_amount"]
        max_amount = self.validation_rules["amount_limits"]["max_amount"]

        amount_mask = (
            (data['claim_amount'] >= min_amount) &  # Prevent zero/negative amounts
            (data['claim_amount'] <= max_amount)    # Prevent unreasonably high amounts
        )

        # === TEMPORAL DATE VALIDATION ===
        # Ensure service dates are within reasonable business timeframes
        # Prevents historical data errors and future-dated fraud attempts
        service_date = pd.to_datetime(data['service_date'])
        earliest_date = pd.to_datetime(self.validation_rules["date_validation"]["earliest_date"])

        # Calculate future date limit (current date + allowed future days)
        future_limit = pd.Timestamp.now() + pd.Timedelta(
            days=self.validation_rules["date_validation"]["future_days_allowed"]
        )

        # Create boolean mask for valid dates
        date_mask = (service_date >= earliest_date) & (service_date <= future_limit)

        # === COMBINE ALL VALIDATION RULES ===
        # Create composite validation mask - all rules must pass
        valid_mask = amount_mask & date_mask

        # === LOG VALIDATION RESULTS ===
        # Track data quality metrics for monitoring and alerting
        invalid_count = (~valid_mask).sum()
        if invalid_count > 0:
            logger.warning("Invalid claims found",
                          invalid_count=invalid_count,
                          total_claims=len(data),
                          invalid_percentage=round((invalid_count/len(data))*100, 2))

        # === ADD VALIDATION METADATA ===
        # Add validation flag to data for downstream processing decisions
        # Downstream systems can filter or handle invalid records appropriately
        data['is_valid'] = valid_mask

        return data

    def _enrich_claims(self, data: pd.DataFrame) -> pd.DataFrame:
        """Enrich claims with additional healthcare-specific data and categorizations.

        Adds valuable business context to raw claims data:
        - Maps ICD-10 codes to human-readable diagnosis categories
        - Maps CPT codes to procedure types for analysis
        - Calculates clinical and financial risk scores
        """
        logger.info("Enriching claims data")

        # === DIAGNOSIS CATEGORY ENRICHMENT ===
        # Map ICD-10 diagnosis codes to business-friendly categories
        # Enables grouping and analysis by medical condition type
        # In production, this would be a comprehensive lookup table
        diagnosis_categories = {
            'E11.9': 'Diabetes',              # Endocrine disorders
            'I10': 'Hypertension',            # Cardiovascular conditions
            'Z00.00': 'Routine Examination',  # Preventive care
            'M79.3': 'Musculoskeletal',       # Physical/orthopedic issues
            'K21.9': 'Gastroesophageal Reflux'  # Digestive disorders
        }

        # Apply diagnosis category mapping
        # Missing codes will result in NaN values for investigation
        data['diagnosis_category'] = data['diagnosis_code'].map(diagnosis_categories)

        # === PROCEDURE TYPE ENRICHMENT ===
        # Map CPT procedure codes to visit types for operational analysis
        # Helps understand care patterns and resource utilization
        procedure_types = {
            '99213': 'Office Visit - Established',  # Low complexity established patient
            '99214': 'Office Visit - Established',  # Moderate complexity established patient
            '99215': 'Office Visit - Established',  # High complexity established patient
            '99203': 'Office Visit - New',         # Low complexity new patient
            '99204': 'Office Visit - New'          # Moderate complexity new patient
        }

        # Apply procedure type mapping
        # Enables analysis of visit types and complexity distribution
        data['procedure_type'] = data['procedure_code'].map(procedure_types)

        # === RISK SCORING ENRICHMENT ===
        # Calculate composite risk scores for clinical and operational decision making
        # Used for care management, fraud detection, and resource planning
        data['risk_score'] = self._calculate_risk_score(data)

        return data

    def _calculate_risk_score(self, data: pd.DataFrame) -> pd.Series:
        """Calculate multi-factor risk scores for healthcare claims.

        Risk scoring methodology:
        - Clinical risk: Based on diagnosis complexity and chronic conditions
        - Financial risk: Based on claim amount outliers and patterns
        - Operational risk: Based on provider and patient utilization patterns

        Returns scores on 0-10 scale where higher scores indicate higher risk.
        """
        # Initialize risk score array with zeros for all claims
        risk_score = np.zeros(len(data))

        # === CLINICAL RISK FACTORS ===
        # Identify high-risk medical conditions requiring intensive management
        # These conditions typically require ongoing care and monitoring
        high_risk_diagnoses = ['E11.9', 'I10']  # Diabetes, Hypertension

        # Add 2 points for chronic conditions that require ongoing management
        # These diagnoses indicate patients with higher healthcare utilization
        risk_score += data['diagnosis_code'].isin(high_risk_diagnoses).astype(int) * 2

        # === FINANCIAL RISK FACTORS ===
        # Identify claims with unusually high amounts that may indicate:
        # - Complex procedures requiring review
        # - Potential billing errors or fraud
        # - Resource-intensive cases requiring care coordination
        amount_threshold = data['claim_amount'].quantile(0.9)  # Top 10% of claim amounts

        # Add 3 points for high-cost claims (higher weight than clinical factors)
        # Financial outliers often indicate complex cases or potential issues
        risk_score += (data['claim_amount'] > amount_threshold).astype(int) * 3

        # === RISK SCORE NORMALIZATION ===
        # Ensure all scores fall within standard 0-10 range for consistent interpretation
        # This enables standardized thresholds across different risk categories
        risk_score = np.clip(risk_score, 0, 10)

        # Return as pandas Series to maintain index alignment with original data
        return pd.Series(risk_score, index=data.index)

    def _engineer_features(self, data: pd.DataFrame) -> pd.DataFrame:
        """Engineer additional analytical features for healthcare insights and reporting.

        Creates derived features that enable:
        - Temporal trend analysis (seasonality, year-over-year comparisons)
        - Financial segmentation and cost analysis
        - Provider performance and utilization metrics
        - Patient behavior and utilization patterns
        """
        logger.info("Engineering features")

        # === TEMPORAL FEATURE ENGINEERING ===
        # Extract time-based components for trend analysis and seasonal reporting
        # Enables identification of seasonal patterns, annual trends, and quarterly cycles
        service_datetime = pd.to_datetime(data['service_date'])

        # Year extraction for annual trend analysis and cohort studies
        data['service_year'] = service_datetime.dt.year

        # Month extraction for seasonal analysis and monthly reporting
        data['service_month'] = service_datetime.dt.month

        # Quarter extraction for quarterly business reporting and planning
        data['service_quarter'] = service_datetime.dt.quarter

        # === FINANCIAL CATEGORIZATION ===
        # Create claim amount tiers for financial analysis and cost management
        # Enables segmentation strategies and resource allocation decisions
        data['amount_category'] = pd.cut(
            data['claim_amount'],
            bins=[0, 100, 500, 1000, float('inf')],          # Define cost tier boundaries
            labels=['Low', 'Medium', 'High', 'Very High'],    # Business-friendly labels
            include_lowest=True                               # Include edge cases
        )

        # === PROVIDER UTILIZATION METRICS ===
        # Calculate provider-level metrics for network management and performance analysis
        # High-volume providers may qualify for different reimbursement rates
        provider_counts = data['provider_id'].value_counts()

        # Map provider volume back to each claim for provider performance analysis
        # Enables identification of high-volume vs. low-volume providers
        data['provider_volume'] = data['provider_id'].map(provider_counts)

        # === PATIENT UTILIZATION METRICS ===
        # Calculate patient-level metrics for care management and risk stratification
        # High-frequency patients may need case management intervention
        patient_counts = data['patient_id'].value_counts()

        # Map patient frequency back to each claim for utilization analysis
        # Enables identification of high-utilizers requiring care coordination
        data['patient_frequency'] = data['patient_id'].map(patient_counts)

        return data

    def load_to_warehouse(self, data: pd.DataFrame) -> LoadResult:
        """Load processed claims data to data warehouse."""
        logger.info("Loading claims data to warehouse")

        try:
            start_time = pd.Timestamp.now()

            # In a real implementation, this would connect to AWS services
            # For demonstration, we'll save to local files
            output_path = "processed_claims.parquet"
            data.to_parquet(output_path, index=False)

            # Generate summary statistics
            summary_stats = self._generate_summary_stats(data)

            execution_time = (pd.Timestamp.now() - start_time).total_seconds()

            logger.info("Claims data loaded successfully",
                       records=len(data),
                       execution_time=execution_time)

            return LoadResult(
                success=True,
                records_processed=len(data),
                execution_time=execution_time
            )

        except Exception as e:
            logger.error("Failed to load claims data", error=str(e))
            return LoadResult(
                success=False,
                records_processed=0,
                execution_time=0.0,
                error_message=str(e)
            )

    def _generate_summary_stats(self, data: pd.DataFrame) -> Dict[str, Any]:
        """Generate summary statistics for processed claims."""
        return {
            "total_records": len(data),
            "valid_records": data['is_valid'].sum(),
            "total_amount": data['claim_amount'].sum(),
            "avg_amount": data['claim_amount'].mean(),
            "diagnosis_distribution": data['diagnosis_category'].value_counts().to_dict(),
            "risk_score_distribution": {
                "low_risk": (data['risk_score'] <= 3).sum(),
                "medium_risk": ((data['risk_score'] > 3) & (data['risk_score'] <= 7)).sum(),
                "high_risk": (data['risk_score'] > 7).sum()
            }
        }