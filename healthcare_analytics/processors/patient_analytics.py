"""Patient analytics processor for healthcare insights and risk scoring."""

from typing import Dict, Any, List, Optional
from dataclasses import dataclass
import pandas as pd
import numpy as np
import structlog
from healthcare_analytics.utils.config import Config

logger = structlog.get_logger(__name__)


@dataclass
class AnalyticsResult:
    """Result of patient analytics processing."""
    success: bool
    patients_processed: int
    execution_time: float
    insights_generated: int
    error_message: Optional[str] = None


class PatientAnalyticsProcessor:
    """Generates patient insights and risk scores for healthcare analytics."""

    def __init__(self, config: Config):
        """Initialize patient analytics processor."""
        self.config = config
        self.risk_factors = self._load_risk_factors()

    def _load_risk_factors(self) -> Dict[str, Dict[str, float]]:
        """Load risk factor weights for different conditions."""
        return {
            "cardiovascular": {
                "age_factor": 0.1,
                "diabetes_history": 2.5,
                "hypertension_history": 2.0,
                "smoking_status": 1.5,
                "bmi_factor": 0.05
            },
            "diabetes": {
                "age_factor": 0.08,
                "family_history": 1.8,
                "bmi_factor": 0.08,
                "hypertension_history": 1.2,
                "activity_level": -0.5
            },
            "readmission": {
                "previous_admissions": 0.8,
                "comorbidity_count": 0.6,
                "age_factor": 0.05,
                "socioeconomic_factor": 0.3,
                "medication_adherence": -1.2
            }
        }

    def generate_patient_insights(self) -> AnalyticsResult:
        """Generate comprehensive patient insights and risk scores."""
        logger.info("Starting patient analytics generation")

        try:
            start_time = pd.Timestamp.now()

            # Load patient data
            patient_data = self._load_patient_data()

            # Generate risk scores
            risk_scores = self._calculate_comprehensive_risk_scores(patient_data)

            # Generate patient segments
            segments = self._create_patient_segments(patient_data, risk_scores)

            # Generate insights
            insights = self._generate_clinical_insights(patient_data, risk_scores, segments)

            # Create recommendations
            recommendations = self._generate_care_recommendations(patient_data, risk_scores)

            execution_time = (pd.Timestamp.now() - start_time).total_seconds()

            logger.info("Patient analytics completed",
                       patients_processed=len(patient_data),
                       insights_generated=len(insights),
                       execution_time=execution_time)

            return AnalyticsResult(
                success=True,
                patients_processed=len(patient_data),
                execution_time=execution_time,
                insights_generated=len(insights)
            )

        except Exception as e:
            execution_time = (pd.Timestamp.now() - start_time).total_seconds()
            logger.error("Patient analytics failed", error=str(e))

            return AnalyticsResult(
                success=False,
                patients_processed=0,
                execution_time=execution_time,
                insights_generated=0,
                error_message=str(e)
            )

    def _load_patient_data(self) -> pd.DataFrame:
        """Load patient data for analytics."""
        # Generate sample patient data for demonstration
        np.random.seed(42)
        n_patients = 5000

        # Generate patient demographics
        patients = {
            'patient_id': [f"PAT{i:05d}" for i in range(1, n_patients + 1)],
            'age': np.random.normal(55, 15, n_patients).clip(18, 100).astype(int),
            'gender': np.random.choice(['M', 'F'], n_patients),
            'bmi': np.random.normal(28, 6, n_patients).clip(15, 50),
            'smoking_status': np.random.choice(['Never', 'Former', 'Current'], n_patients, p=[0.6, 0.3, 0.1]),
            'diabetes_history': np.random.choice([0, 1], n_patients, p=[0.85, 0.15]),
            'hypertension_history': np.random.choice([0, 1], n_patients, p=[0.7, 0.3]),
            'family_history_cardiovascular': np.random.choice([0, 1], n_patients, p=[0.75, 0.25]),
            'previous_admissions': np.random.poisson(1.2, n_patients),
            'comorbidity_count': np.random.poisson(2.5, n_patients),
            'medication_adherence': np.random.normal(0.8, 0.2, n_patients).clip(0, 1),
            'socioeconomic_score': np.random.normal(50, 20, n_patients).clip(0, 100),
            'activity_level': np.random.choice(['Low', 'Moderate', 'High'], n_patients, p=[0.4, 0.4, 0.2])
        }

        df = pd.DataFrame(patients)

        # Add derived features
        df['age_group'] = pd.cut(df['age'], bins=[0, 30, 50, 65, 100], labels=['Young', 'Middle', 'Senior', 'Elderly'])
        df['bmi_category'] = pd.cut(df['bmi'], bins=[0, 18.5, 25, 30, 100],
                                   labels=['Underweight', 'Normal', 'Overweight', 'Obese'])

        return df

    def _calculate_comprehensive_risk_scores(self, patient_data: pd.DataFrame) -> pd.DataFrame:
        """Calculate comprehensive risk scores for various conditions."""
        logger.info("Calculating patient risk scores")

        risk_scores = pd.DataFrame(index=patient_data.index)

        # Cardiovascular risk score
        risk_scores['cardiovascular_risk'] = self._calculate_cardiovascular_risk(patient_data)

        # Diabetes risk score
        risk_scores['diabetes_risk'] = self._calculate_diabetes_risk(patient_data)

        # Readmission risk score
        risk_scores['readmission_risk'] = self._calculate_readmission_risk(patient_data)

        # Overall risk score (weighted average)
        risk_scores['overall_risk'] = (
            risk_scores['cardiovascular_risk'] * 0.4 +
            risk_scores['diabetes_risk'] * 0.3 +
            risk_scores['readmission_risk'] * 0.3
        )

        # Normalize all scores to 0-100 scale
        for col in risk_scores.columns:
            risk_scores[col] = ((risk_scores[col] - risk_scores[col].min()) /
                               (risk_scores[col].max() - risk_scores[col].min()) * 100)

        return risk_scores

    def _calculate_cardiovascular_risk(self, data: pd.DataFrame) -> pd.Series:
        """Calculate cardiovascular disease risk score."""
        factors = self.risk_factors["cardiovascular"]

        risk_score = (
            data['age'] * factors['age_factor'] +
            data['diabetes_history'] * factors['diabetes_history'] +
            data['hypertension_history'] * factors['hypertension_history'] +
            (data['smoking_status'] == 'Current').astype(int) * factors['smoking_status'] +
            data['bmi'] * factors['bmi_factor']
        )

        return risk_score

    def _calculate_diabetes_risk(self, data: pd.DataFrame) -> pd.Series:
        """Calculate type 2 diabetes risk score."""
        factors = self.risk_factors["diabetes"]

        activity_mapping = {'Low': 0, 'Moderate': 1, 'High': 2}
        activity_numeric = data['activity_level'].map(activity_mapping)

        risk_score = (
            data['age'] * factors['age_factor'] +
            data['family_history_cardiovascular'] * factors['family_history'] +
            data['bmi'] * factors['bmi_factor'] +
            data['hypertension_history'] * factors['hypertension_history'] +
            activity_numeric * factors['activity_level']
        )

        return risk_score

    def _calculate_readmission_risk(self, data: pd.DataFrame) -> pd.Series:
        """Calculate hospital readmission risk score."""
        factors = self.risk_factors["readmission"]

        risk_score = (
            data['previous_admissions'] * factors['previous_admissions'] +
            data['comorbidity_count'] * factors['comorbidity_count'] +
            data['age'] * factors['age_factor'] +
            (100 - data['socioeconomic_score']) * factors['socioeconomic_factor'] / 100 +
            (1 - data['medication_adherence']) * factors['medication_adherence']
        )

        return risk_score

    def _create_patient_segments(self, patient_data: pd.DataFrame, risk_scores: pd.DataFrame) -> pd.DataFrame:
        """Create patient segments based on risk profiles and characteristics."""
        logger.info("Creating patient segments")

        segments = pd.DataFrame(index=patient_data.index)

        # Risk-based segmentation
        segments['risk_tier'] = pd.cut(
            risk_scores['overall_risk'],
            bins=[0, 25, 50, 75, 100],
            labels=['Low Risk', 'Moderate Risk', 'High Risk', 'Critical Risk']
        )

        # Age-based care management segments
        segments['care_management_tier'] = patient_data['age_group'].map({
            'Young': 'Preventive Care',
            'Middle': 'Risk Management',
            'Senior': 'Chronic Care',
            'Elderly': 'Complex Care'
        })

        # Intervention priority
        high_risk_conditions = (
            (risk_scores['cardiovascular_risk'] > 75) |
            (risk_scores['diabetes_risk'] > 75) |
            (risk_scores['readmission_risk'] > 75)
        )

        segments['intervention_priority'] = np.where(
            high_risk_conditions, 'Immediate',
            np.where(risk_scores['overall_risk'] > 50, 'Within 30 days', 'Routine')
        )

        return segments

    def _generate_clinical_insights(self, patient_data: pd.DataFrame,
                                  risk_scores: pd.DataFrame,
                                  segments: pd.DataFrame) -> List[Dict[str, Any]]:
        """Generate clinical insights from patient analytics."""
        logger.info("Generating clinical insights")

        insights = []

        # Population health insights
        insights.append({
            "type": "population_health",
            "title": "High-Risk Patient Distribution",
            "description": f"{(segments['risk_tier'] == 'Critical Risk').sum()} patients require immediate intervention",
            "data": segments['risk_tier'].value_counts().to_dict(),
            "recommendation": "Prioritize outreach to critical risk patients"
        })

        # Disease prevalence insights
        diabetes_prevalence = patient_data['diabetes_history'].mean() * 100
        hypertension_prevalence = patient_data['hypertension_history'].mean() * 100

        insights.append({
            "type": "disease_prevalence",
            "title": "Chronic Disease Prevalence",
            "description": f"Diabetes: {diabetes_prevalence:.1f}%, Hypertension: {hypertension_prevalence:.1f}%",
            "data": {
                "diabetes": diabetes_prevalence,
                "hypertension": hypertension_prevalence
            },
            "recommendation": "Implement targeted prevention programs"
        })

        # Risk correlation insights
        correlation_data = risk_scores.corr()
        strongest_correlation = correlation_data.abs().unstack().sort_values(ascending=False)
        strongest_correlation = strongest_correlation[strongest_correlation < 1.0].iloc[0]

        insights.append({
            "type": "risk_correlation",
            "title": "Risk Factor Correlations",
            "description": f"Strongest correlation found between risk factors",
            "data": correlation_data.to_dict(),
            "recommendation": "Address correlated risk factors simultaneously"
        })

        # Intervention opportunity insights
        high_bmi_diabetes_risk = patient_data[
            (patient_data['bmi'] > 30) & (risk_scores['diabetes_risk'] > 60)
        ]

        insights.append({
            "type": "intervention_opportunity",
            "title": "Weight Management Intervention",
            "description": f"{len(high_bmi_diabetes_risk)} obese patients at high diabetes risk",
            "data": {"target_patients": len(high_bmi_diabetes_risk)},
            "recommendation": "Implement weight management program for high-risk patients"
        })

        return insights

    def _generate_care_recommendations(self, patient_data: pd.DataFrame,
                                     risk_scores: pd.DataFrame) -> List[Dict[str, Any]]:
        """Generate personalized care recommendations."""
        logger.info("Generating care recommendations")

        recommendations = []

        # Identify patients for specific interventions
        for idx, patient in patient_data.iterrows():
            patient_recommendations = []

            # Cardiovascular risk interventions
            if risk_scores.loc[idx, 'cardiovascular_risk'] > 75:
                patient_recommendations.append({
                    "type": "cardiovascular",
                    "priority": "high",
                    "intervention": "Cardiology consultation and lifestyle modification program"
                })

            # Diabetes risk interventions
            if risk_scores.loc[idx, 'diabetes_risk'] > 75:
                patient_recommendations.append({
                    "type": "diabetes_prevention",
                    "priority": "high",
                    "intervention": "Diabetes prevention program enrollment"
                })

            # Readmission risk interventions
            if risk_scores.loc[idx, 'readmission_risk'] > 75:
                patient_recommendations.append({
                    "type": "care_coordination",
                    "priority": "high",
                    "intervention": "Enhanced care coordination and medication reconciliation"
                })

            if patient_recommendations:
                recommendations.append({
                    "patient_id": patient['patient_id'],
                    "recommendations": patient_recommendations
                })

        return recommendations