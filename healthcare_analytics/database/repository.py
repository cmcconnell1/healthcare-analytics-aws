"""Repository pattern implementation for healthcare data access."""

from typing import List, Optional, Dict, Any, Tuple
from datetime import date, datetime
from sqlalchemy.orm import Session
from sqlalchemy import and_, or_, func, desc, asc
from healthcare_analytics.models.claims import ClaimRecord, Patient, Provider, DiagnosisCode, ProcedureCode
from healthcare_analytics.database.connection import get_session
import structlog

logger = structlog.get_logger(__name__)


class BaseRepository:
    """Base repository with common CRUD operations."""

    def __init__(self, model_class):
        self.model_class = model_class

    def create(self, session: Session, **kwargs) -> Any:
        """Create a new record."""
        instance = self.model_class(**kwargs)
        session.add(instance)
        session.flush()
        return instance

    def get_by_id(self, session: Session, record_id: int) -> Optional[Any]:
        """Get record by ID."""
        return session.query(self.model_class).filter(self.model_class.id == record_id).first()

    def get_all(self, session: Session, limit: int = 1000, offset: int = 0) -> List[Any]:
        """Get all records with pagination."""
        return session.query(self.model_class).offset(offset).limit(limit).all()

    def update(self, session: Session, record_id: int, **kwargs) -> Optional[Any]:
        """Update record by ID."""
        instance = self.get_by_id(session, record_id)
        if instance:
            for key, value in kwargs.items():
                setattr(instance, key, value)
            session.flush()
        return instance

    def delete(self, session: Session, record_id: int) -> bool:
        """Delete record by ID."""
        instance = self.get_by_id(session, record_id)
        if instance:
            session.delete(instance)
            session.flush()
            return True
        return False


class ClaimsRepository(BaseRepository):
    """Repository for claims data operations."""

    def __init__(self):
        super().__init__(ClaimRecord)

    def get_by_claim_id(self, session: Session, claim_id: str) -> Optional[ClaimRecord]:
        """Get claim by claim ID."""
        return session.query(ClaimRecord).filter(ClaimRecord.claim_id == claim_id).first()

    def get_claims_by_patient(self, session: Session, patient_id: str,
                             limit: int = 100) -> List[ClaimRecord]:
        """Get all claims for a specific patient."""
        return (session.query(ClaimRecord)
                .filter(ClaimRecord.patient_id == patient_id)
                .order_by(desc(ClaimRecord.service_date))
                .limit(limit)
                .all())

    def get_claims_by_provider(self, session: Session, provider_id: str,
                              start_date: Optional[date] = None,
                              end_date: Optional[date] = None,
                              limit: int = 1000) -> List[ClaimRecord]:
        """Get claims for a specific provider within date range."""
        query = session.query(ClaimRecord).filter(ClaimRecord.provider_id == provider_id)

        if start_date:
            query = query.filter(ClaimRecord.service_date >= start_date)
        if end_date:
            query = query.filter(ClaimRecord.service_date <= end_date)

        return query.order_by(desc(ClaimRecord.service_date)).limit(limit).all()

    def get_high_risk_claims(self, session: Session, min_risk_score: int = 7,
                           limit: int = 500) -> List[ClaimRecord]:
        """Get high-risk claims based on risk score."""
        return (session.query(ClaimRecord)
                .filter(ClaimRecord.risk_score >= min_risk_score)
                .order_by(desc(ClaimRecord.risk_score), desc(ClaimRecord.claim_amount))
                .limit(limit)
                .all())

    def get_claims_by_diagnosis(self, session: Session, diagnosis_code: str,
                               start_date: Optional[date] = None,
                               end_date: Optional[date] = None) -> List[ClaimRecord]:
        """Get claims for a specific diagnosis code."""
        query = session.query(ClaimRecord).filter(ClaimRecord.diagnosis_code == diagnosis_code)

        if start_date:
            query = query.filter(ClaimRecord.service_date >= start_date)
        if end_date:
            query = query.filter(ClaimRecord.service_date <= end_date)

        return query.order_by(desc(ClaimRecord.service_date)).all()

    def get_claims_summary_by_month(self, session: Session, year: int) -> List[Dict[str, Any]]:
        """Get monthly claims summary for a specific year."""
        result = (session.query(
            ClaimRecord.service_month,
            func.count(ClaimRecord.id).label('total_claims'),
            func.sum(ClaimRecord.claim_amount).label('total_amount'),
            func.avg(ClaimRecord.claim_amount).label('avg_amount'),
            func.count(func.distinct(ClaimRecord.patient_id)).label('unique_patients'),
            func.count(func.distinct(ClaimRecord.provider_id)).label('unique_providers')
        )
        .filter(ClaimRecord.service_year == year)
        .group_by(ClaimRecord.service_month)
        .order_by(ClaimRecord.service_month)
        .all())

        return [
            {
                'month': row.service_month,
                'total_claims': row.total_claims,
                'total_amount': float(row.total_amount or 0),
                'avg_amount': float(row.avg_amount or 0),
                'unique_patients': row.unique_patients,
                'unique_providers': row.unique_providers
            }
            for row in result
        ]

    def get_top_diagnosis_codes(self, session: Session, limit: int = 20,
                               start_date: Optional[date] = None,
                               end_date: Optional[date] = None) -> List[Dict[str, Any]]:
        """Get top diagnosis codes by frequency."""
        query = session.query(
            ClaimRecord.diagnosis_code,
            func.count(ClaimRecord.id).label('claim_count'),
            func.sum(ClaimRecord.claim_amount).label('total_amount'),
            func.avg(ClaimRecord.claim_amount).label('avg_amount'),
            func.count(func.distinct(ClaimRecord.patient_id)).label('unique_patients')
        )

        if start_date:
            query = query.filter(ClaimRecord.service_date >= start_date)
        if end_date:
            query = query.filter(ClaimRecord.service_date <= end_date)

        result = (query.group_by(ClaimRecord.diagnosis_code)
                 .order_by(desc(func.count(ClaimRecord.id)))
                 .limit(limit)
                 .all())

        return [
            {
                'diagnosis_code': row.diagnosis_code,
                'claim_count': row.claim_count,
                'total_amount': float(row.total_amount or 0),
                'avg_amount': float(row.avg_amount or 0),
                'unique_patients': row.unique_patients
            }
            for row in result
        ]

    def bulk_insert_claims(self, session: Session, claims_data: List[Dict[str, Any]]) -> int:
        """Bulk insert claims data."""
        try:
            session.bulk_insert_mappings(ClaimRecord, claims_data)
            session.flush()
            logger.info("Bulk insert completed", records_count=len(claims_data))
            return len(claims_data)
        except Exception as e:
            logger.error("Bulk insert failed", error=str(e))
            raise


class PatientRepository(BaseRepository):
    """Repository for patient data operations."""

    def __init__(self):
        super().__init__(Patient)

    def get_by_patient_id(self, session: Session, patient_id: str) -> Optional[Patient]:
        """Get patient by patient ID."""
        return session.query(Patient).filter(Patient.patient_id == patient_id).first()

    def get_high_risk_patients(self, session: Session, risk_tier: str = 'Critical Risk',
                              limit: int = 100) -> List[Patient]:
        """Get high-risk patients."""
        return (session.query(Patient)
                .filter(Patient.risk_tier == risk_tier)
                .order_by(desc(Patient.avg_risk_score), desc(Patient.total_claims_amount))
                .limit(limit)
                .all())

    def search_patients(self, session: Session, search_term: str,
                       limit: int = 50) -> List[Patient]:
        """Search patients by patient ID or name patterns."""
        search_pattern = f"%{search_term}%"
        return (session.query(Patient)
                .filter(Patient.patient_id.like(search_pattern))
                .limit(limit)
                .all())

    def get_patients_by_demographics(self, session: Session, gender: Optional[str] = None,
                                   state: Optional[str] = None,
                                   age_min: Optional[int] = None,
                                   age_max: Optional[int] = None) -> List[Patient]:
        """Get patients by demographic criteria."""
        query = session.query(Patient)

        if gender:
            query = query.filter(Patient.gender == gender)
        if state:
            query = query.filter(Patient.state == state)
        if age_min or age_max:
            today = date.today()
            if age_max:
                min_birth_date = date(today.year - age_max - 1, today.month, today.day)
                query = query.filter(Patient.date_of_birth >= min_birth_date)
            if age_min:
                max_birth_date = date(today.year - age_min, today.month, today.day)
                query = query.filter(Patient.date_of_birth <= max_birth_date)

        return query.limit(1000).all()

    def update_patient_analytics(self, session: Session, patient_id: str) -> None:
        """Update patient analytics fields based on claims data."""
        # Get patient
        patient = self.get_by_patient_id(session, patient_id)
        if not patient:
            return

        # Calculate analytics from claims
        claims_summary = (session.query(
            func.count(ClaimRecord.id).label('total_claims'),
            func.sum(ClaimRecord.claim_amount).label('total_amount'),
            func.avg(ClaimRecord.risk_score).label('avg_risk'),
            func.max(ClaimRecord.service_date).label('last_visit')
        )
        .filter(ClaimRecord.patient_id == patient_id)
        .first())

        if claims_summary:
            patient.total_claims_count = claims_summary.total_claims or 0
            patient.total_claims_amount = claims_summary.total_amount or 0
            patient.avg_risk_score = claims_summary.avg_risk
            patient.last_visit_date = claims_summary.last_visit

            # Determine risk tier based on avg_risk_score
            if patient.avg_risk_score:
                if patient.avg_risk_score >= 8:
                    patient.risk_tier = 'Critical Risk'
                elif patient.avg_risk_score >= 6:
                    patient.risk_tier = 'High Risk'
                elif patient.avg_risk_score >= 4:
                    patient.risk_tier = 'Medium Risk'
                elif patient.avg_risk_score >= 2:
                    patient.risk_tier = 'Low Risk'
                else:
                    patient.risk_tier = 'Minimal Risk'

            session.flush()


class ProviderRepository(BaseRepository):
    """Repository for provider data operations."""

    def __init__(self):
        super().__init__(Provider)

    def get_by_provider_id(self, session: Session, provider_id: str) -> Optional[Provider]:
        """Get provider by provider ID."""
        return session.query(Provider).filter(Provider.provider_id == provider_id).first()

    def get_by_npi(self, session: Session, npi_number: str) -> Optional[Provider]:
        """Get provider by NPI number."""
        return session.query(Provider).filter(Provider.npi_number == npi_number).first()

    def get_providers_by_specialty(self, session: Session, specialty: str) -> List[Provider]:
        """Get providers by specialty."""
        return (session.query(Provider)
                .filter(Provider.specialty.ilike(f"%{specialty}%"))
                .order_by(Provider.provider_name)
                .all())

    def get_top_providers_by_volume(self, session: Session, limit: int = 50) -> List[Provider]:
        """Get top providers by claims volume."""
        return (session.query(Provider)
                .filter(Provider.total_claims_count > 0)
                .order_by(desc(Provider.total_claims_count))
                .limit(limit)
                .all())

    def update_provider_analytics(self, session: Session, provider_id: str) -> None:
        """Update provider analytics fields based on claims data."""
        provider = self.get_by_provider_id(session, provider_id)
        if not provider:
            return

        # Calculate analytics from claims
        claims_summary = (session.query(
            func.count(ClaimRecord.id).label('total_claims'),
            func.sum(ClaimRecord.claim_amount).label('total_amount'),
            func.avg(ClaimRecord.claim_amount).label('avg_amount'),
            func.avg(ClaimRecord.risk_score).label('avg_risk'),
            func.sum(func.case([(ClaimRecord.claim_status == 'PAID', 1)], else_=0)).label('paid_claims')
        )
        .filter(ClaimRecord.provider_id == provider_id)
        .first())

        if claims_summary and claims_summary.total_claims:
            provider.total_claims_count = claims_summary.total_claims
            provider.total_claims_amount = claims_summary.total_amount or 0
            provider.avg_claim_amount = claims_summary.avg_amount
            provider.avg_patient_risk = claims_summary.avg_risk
            provider.payment_rate = (claims_summary.paid_claims / claims_summary.total_claims
                                   if claims_summary.total_claims > 0 else 0)

            session.flush()


# Repository factory for easy access
class RepositoryFactory:
    """Factory for creating repository instances."""

    _repositories = {
        'claims': ClaimsRepository,
        'patients': PatientRepository,
        'providers': ProviderRepository
    }

    @classmethod
    def get_repository(cls, repo_name: str):
        """Get repository instance by name."""
        if repo_name not in cls._repositories:
            raise ValueError(f"Unknown repository: {repo_name}")
        return cls._repositories[repo_name]()

    @classmethod
    def get_all_repositories(cls) -> Dict[str, Any]:
        """Get all repository instances."""
        return {name: repo_class() for name, repo_class in cls._repositories.items()}