"""Claims data models for healthcare analytics."""

from datetime import date, datetime
from decimal import Decimal
from typing import Optional
from sqlalchemy import Column, String, Date, DateTime, Numeric, Integer, Text, Index
from sqlalchemy.dialects.postgresql import UUID
from healthcare_analytics.models.base import BaseModel
import uuid


class ClaimRecord(BaseModel):
    """Healthcare claim record model."""

    __tablename__ = 'claims'

    # Primary identifiers
    claim_id = Column(String(50), unique=True, nullable=False, index=True)
    patient_id = Column(String(50), nullable=False, index=True)
    provider_id = Column(String(50), nullable=False, index=True)

    # Service information
    service_date = Column(Date, nullable=False, index=True)
    admission_date = Column(Date, nullable=True)
    discharge_date = Column(Date, nullable=True)

    # Medical codes
    diagnosis_code = Column(String(20), nullable=False, index=True)
    diagnosis_description = Column(Text, nullable=True)
    procedure_code = Column(String(20), nullable=False, index=True)
    procedure_description = Column(Text, nullable=True)
    modifier_codes = Column(Text, nullable=True)  # Comma-separated modifiers

    # Financial information
    claim_amount = Column(Numeric(12, 2), nullable=False)
    paid_amount = Column(Numeric(12, 2), nullable=True)
    patient_responsibility = Column(Numeric(12, 2), nullable=True)
    insurance_payment = Column(Numeric(12, 2), nullable=True)

    # Claim status and processing
    claim_status = Column(String(20), nullable=False, index=True)
    submission_date = Column(Date, nullable=True)
    processed_date = Column(Date, nullable=True)
    payment_date = Column(Date, nullable=True)

    # Derived fields for analytics
    service_year = Column(Integer, nullable=True, index=True)
    service_month = Column(Integer, nullable=True, index=True)
    service_quarter = Column(Integer, nullable=True, index=True)
    amount_category = Column(String(20), nullable=True)
    risk_score = Column(Integer, nullable=True, index=True)

    # Data quality and processing metadata
    data_source = Column(String(50), nullable=True)
    processing_batch_id = Column(String(100), nullable=True)
    is_valid = Column(String(10), default='true', nullable=False)
    validation_errors = Column(Text, nullable=True)

    def __repr__(self) -> str:
        return f"<ClaimRecord(claim_id='{self.claim_id}', patient_id='{self.patient_id}', amount={self.claim_amount})>"


class Patient(BaseModel):
    """Patient information model."""

    __tablename__ = 'patients'

    # Patient identifiers
    patient_id = Column(String(50), unique=True, nullable=False, index=True)
    medical_record_number = Column(String(50), nullable=True, index=True)

    # Demographics
    date_of_birth = Column(Date, nullable=True)
    gender = Column(String(1), nullable=True)
    race = Column(String(50), nullable=True)
    ethnicity = Column(String(50), nullable=True)

    # Contact information
    address_line1 = Column(String(200), nullable=True)
    address_line2 = Column(String(200), nullable=True)
    city = Column(String(100), nullable=True)
    state = Column(String(2), nullable=True)
    zip_code = Column(String(10), nullable=True)
    phone_number = Column(String(20), nullable=True)
    email = Column(String(100), nullable=True)

    # Insurance information
    primary_insurance = Column(String(100), nullable=True)
    secondary_insurance = Column(String(100), nullable=True)
    insurance_id = Column(String(50), nullable=True)

    # Risk factors and health indicators
    bmi = Column(Numeric(5, 2), nullable=True)
    smoking_status = Column(String(20), nullable=True)
    alcohol_use = Column(String(20), nullable=True)

    # Chronic conditions
    diabetes_history = Column(String(10), default='false', nullable=False)
    hypertension_history = Column(String(10), default='false', nullable=False)
    heart_disease_history = Column(String(10), default='false', nullable=False)
    cancer_history = Column(String(10), default='false', nullable=False)

    # Analytics fields
    risk_tier = Column(String(20), nullable=True)
    last_visit_date = Column(Date, nullable=True)
    total_claims_count = Column(Integer, default=0)
    total_claims_amount = Column(Numeric(12, 2), default=0)
    avg_risk_score = Column(Numeric(5, 2), nullable=True)

    def __repr__(self) -> str:
        return f"<Patient(patient_id='{self.patient_id}', risk_tier='{self.risk_tier}')>"


class Provider(BaseModel):
    """Healthcare provider information model."""

    __tablename__ = 'providers'

    # Provider identifiers
    provider_id = Column(String(50), unique=True, nullable=False, index=True)
    npi_number = Column(String(10), nullable=True, index=True)
    tax_id = Column(String(20), nullable=True)

    # Provider information
    provider_name = Column(String(200), nullable=False)
    provider_type = Column(String(100), nullable=True)
    specialty = Column(String(100), nullable=True, index=True)
    subspecialty = Column(String(100), nullable=True)

    # Contact information
    address_line1 = Column(String(200), nullable=True)
    address_line2 = Column(String(200), nullable=True)
    city = Column(String(100), nullable=True)
    state = Column(String(2), nullable=True)
    zip_code = Column(String(10), nullable=True)
    phone_number = Column(String(20), nullable=True)
    fax_number = Column(String(20), nullable=True)

    # Certification and licensing
    license_number = Column(String(50), nullable=True)
    license_state = Column(String(2), nullable=True)
    board_certification = Column(Text, nullable=True)

    # Network and affiliation
    network_status = Column(String(20), nullable=True)
    hospital_affiliation = Column(String(200), nullable=True)
    practice_name = Column(String(200), nullable=True)

    # Performance metrics
    total_claims_count = Column(Integer, default=0)
    total_claims_amount = Column(Numeric(12, 2), default=0)
    avg_claim_amount = Column(Numeric(12, 2), nullable=True)
    payment_rate = Column(Numeric(5, 4), nullable=True)  # Percentage as decimal
    avg_patient_risk = Column(Numeric(5, 2), nullable=True)

    def __repr__(self) -> str:
        return f"<Provider(provider_id='{self.provider_id}', name='{self.provider_name}')>"


class DiagnosisCode(BaseModel):
    """ICD-10 diagnosis code reference model."""

    __tablename__ = 'diagnosis_codes'

    # Code information
    diagnosis_code = Column(String(20), unique=True, nullable=False, index=True)
    description = Column(Text, nullable=False)
    category = Column(String(100), nullable=True, index=True)
    subcategory = Column(String(100), nullable=True)

    # Classification
    icd_version = Column(String(10), default='ICD-10', nullable=False)
    billable = Column(String(10), default='true', nullable=False)
    valid_from = Column(Date, nullable=True)
    valid_to = Column(Date, nullable=True)

    # Analytics metadata
    severity_level = Column(String(20), nullable=True)
    chronic_condition = Column(String(10), default='false', nullable=False)
    risk_weight = Column(Numeric(5, 2), default=1.0, nullable=False)

    def __repr__(self) -> str:
        return f"<DiagnosisCode(code='{self.diagnosis_code}', description='{self.description[:50]}...')>"


class ProcedureCode(BaseModel):
    """CPT procedure code reference model."""

    __tablename__ = 'procedure_codes'

    # Code information
    procedure_code = Column(String(20), unique=True, nullable=False, index=True)
    description = Column(Text, nullable=False)
    category = Column(String(100), nullable=True, index=True)
    subcategory = Column(String(100), nullable=True)

    # Classification
    code_type = Column(String(10), default='CPT', nullable=False)  # CPT, HCPCS, etc.
    modifier_applicable = Column(String(10), default='false', nullable=False)
    valid_from = Column(Date, nullable=True)
    valid_to = Column(Date, nullable=True)

    # Financial information
    relative_value_units = Column(Numeric(8, 4), nullable=True)
    average_allowed_amount = Column(Numeric(10, 2), nullable=True)

    def __repr__(self) -> str:
        return f"<ProcedureCode(code='{self.procedure_code}', description='{self.description[:50]}...')>"


# Create indexes for better query performance
Index('idx_claims_patient_service_date', ClaimRecord.patient_id, ClaimRecord.service_date)
Index('idx_claims_provider_service_date', ClaimRecord.provider_id, ClaimRecord.service_date)
Index('idx_claims_diagnosis_service_date', ClaimRecord.diagnosis_code, ClaimRecord.service_date)
Index('idx_claims_amount_status', ClaimRecord.claim_amount, ClaimRecord.claim_status)
Index('idx_claims_risk_score_date', ClaimRecord.risk_score, ClaimRecord.service_date)

# Composite indexes for common query patterns
Index('idx_patients_demographics', Patient.gender, Patient.state, Patient.date_of_birth)
Index('idx_providers_specialty_state', Provider.specialty, Provider.state)


# Data transfer objects for API responses
class ProcessingResult:
    """Result object for claims processing operations."""

    def __init__(self, success: bool, records_processed: int, error_message: Optional[str] = None):
        self.success = success
        self.records_processed = records_processed
        self.error_message = error_message