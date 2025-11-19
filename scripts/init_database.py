#!/usr/bin/env python3
"""Initialize healthcare analytics database with tables and sample data."""

import sys
import argparse
from pathlib import Path
from sqlalchemy import create_engine, text
from healthcare_analytics.utils.config import Config
from healthcare_analytics.utils.logger import configure_logging, get_logger
from healthcare_analytics.models.base import Base
from healthcare_analytics.database.connection import DatabaseManager

# Add project root to path
project_root = Path(__file__).parent.parent
sys.path.insert(0, str(project_root))

logger = get_logger(__name__)


def create_database_if_not_exists(config: Config) -> None:
    """Create database if it doesn't exist."""
    db_config = config.database_config

    # Connect to postgres database to create our database
    postgres_config = db_config.copy()
    postgres_config['database'] = 'postgres'

    # Build connection string for postgres database
    connection_string = (
        f"postgresql+psycopg2://{postgres_config['username']}:{postgres_config['password']}"
        f"@{postgres_config['host']}:{postgres_config['port']}/postgres"
    )

    engine = create_engine(connection_string, isolation_level='AUTOCOMMIT')

    try:
        with engine.connect() as conn:
            # Check if database exists
            result = conn.execute(text(
                "SELECT 1 FROM pg_database WHERE datname = :dbname"
            ), {"dbname": db_config['database']})

            if not result.fetchone():
                logger.info("Creating database", database=db_config['database'])
                conn.execute(text(f"CREATE DATABASE {db_config['database']}"))
                logger.info("Database created successfully")
            else:
                logger.info("Database already exists", database=db_config['database'])

    except Exception as e:
        logger.error("Failed to create database", error=str(e))
        raise
    finally:
        engine.dispose()


def create_tables(db_manager: DatabaseManager) -> None:
    """Create all tables in the database."""
    try:
        logger.info("Creating database tables")
        Base.metadata.create_all(db_manager.engine)
        logger.info("All tables created successfully")

        # Log created tables
        inspector = db_manager.engine.dialect.get_table_names(db_manager.engine.connect())
        logger.info("Created tables", tables=inspector)

    except Exception as e:
        logger.error("Failed to create tables", error=str(e))
        raise


def insert_reference_data(db_manager: DatabaseManager) -> None:
    """Insert reference data for diagnosis and procedure codes."""
    from healthcare_analytics.models.claims import DiagnosisCode, ProcedureCode

    logger.info("Inserting reference data")

    try:
        with db_manager.get_session() as session:
            # Insert sample diagnosis codes
            diagnosis_codes = [
                {
                    'diagnosis_code': 'E11.9',
                    'description': 'Type 2 diabetes mellitus without complications',
                    'category': 'Endocrine, nutritional and metabolic diseases',
                    'chronic_condition': 'true',
                    'risk_weight': 2.5
                },
                {
                    'diagnosis_code': 'I10',
                    'description': 'Essential (primary) hypertension',
                    'category': 'Diseases of the circulatory system',
                    'chronic_condition': 'true',
                    'risk_weight': 2.0
                },
                {
                    'diagnosis_code': 'Z00.00',
                    'description': 'Encounter for general adult medical examination without abnormal findings',
                    'category': 'Factors influencing health status',
                    'chronic_condition': 'false',
                    'risk_weight': 0.5
                },
                {
                    'diagnosis_code': 'M79.3',
                    'description': 'Panniculitis, unspecified',
                    'category': 'Diseases of the musculoskeletal system',
                    'chronic_condition': 'false',
                    'risk_weight': 1.5
                },
                {
                    'diagnosis_code': 'K21.9',
                    'description': 'Gastro-esophageal reflux disease without esophagitis',
                    'category': 'Diseases of the digestive system',
                    'chronic_condition': 'false',
                    'risk_weight': 1.2
                }
            ]

            for code_data in diagnosis_codes:
                diagnosis = DiagnosisCode(**code_data)
                session.add(diagnosis)

            # Insert sample procedure codes
            procedure_codes = [
                {
                    'procedure_code': '99213',
                    'description': 'Office or other outpatient visit for the evaluation and management of an established patient',
                    'category': 'Evaluation and Management',
                    'relative_value_units': 1.3,
                    'average_allowed_amount': 150.00
                },
                {
                    'procedure_code': '99214',
                    'description': 'Office or other outpatient visit for the evaluation and management of an established patient',
                    'category': 'Evaluation and Management',
                    'relative_value_units': 2.0,
                    'average_allowed_amount': 220.00
                },
                {
                    'procedure_code': '99215',
                    'description': 'Office or other outpatient visit for the evaluation and management of an established patient',
                    'category': 'Evaluation and Management',
                    'relative_value_units': 2.8,
                    'average_allowed_amount': 310.00
                },
                {
                    'procedure_code': '99203',
                    'description': 'Office or other outpatient visit for the evaluation and management of a new patient',
                    'category': 'Evaluation and Management',
                    'relative_value_units': 1.6,
                    'average_allowed_amount': 180.00
                },
                {
                    'procedure_code': '99204',
                    'description': 'Office or other outpatient visit for the evaluation and management of a new patient',
                    'category': 'Evaluation and Management',
                    'relative_value_units': 2.6,
                    'average_allowed_amount': 280.00
                }
            ]

            for code_data in procedure_codes:
                procedure = ProcedureCode(**code_data)
                session.add(procedure)

            session.commit()
            logger.info("Reference data inserted successfully")

    except Exception as e:
        logger.error("Failed to insert reference data", error=str(e))
        raise


def create_sample_data(db_manager: DatabaseManager, num_records: int = 1000) -> None:
    """Create sample claims, patients, and providers data."""
    import pandas as pd
    import numpy as np
    from datetime import date, timedelta
    from healthcare_analytics.models.claims import ClaimRecord, Patient, Provider

    logger.info("Creating sample data", num_records=num_records)

    try:
        with db_manager.get_session() as session:
            np.random.seed(42)  # For reproducible results

            # Create sample providers
            providers = []
            for i in range(1, 51):  # 50 providers
                provider = Provider(
                    provider_id=f"PRV{i:03d}",
                    npi_number=f"{1000000000 + i}",
                    provider_name=f"Provider {i:03d}",
                    provider_type="Physician",
                    specialty=np.random.choice(['Internal Medicine', 'Family Medicine', 'Cardiology', 'Endocrinology']),
                    city="Sample City",
                    state="CA",
                    zip_code="90210"
                )
                providers.append(provider)
                session.add(provider)

            # Create sample patients
            patients = []
            for i in range(1, 501):  # 500 patients
                birth_date = date(2023, 1, 1) - timedelta(days=np.random.randint(18*365, 80*365))
                patient = Patient(
                    patient_id=f"PAT{i:05d}",
                    date_of_birth=birth_date,
                    gender=np.random.choice(['M', 'F']),
                    city="Sample City",
                    state="CA",
                    zip_code="90210",
                    bmi=np.random.normal(28, 6),
                    smoking_status=np.random.choice(['Never', 'Former', 'Current']),
                    diabetes_history=str(np.random.choice([True, False], p=[0.15, 0.85])).lower(),
                    hypertension_history=str(np.random.choice([True, False], p=[0.3, 0.7])).lower()
                )
                patients.append(patient)
                session.add(patient)

            # Create sample claims
            diagnosis_codes = ['E11.9', 'I10', 'Z00.00', 'M79.3', 'K21.9']
            procedure_codes = ['99213', '99214', '99215', '99203', '99204']
            claim_statuses = ['PAID', 'PENDING', 'DENIED']

            for i in range(1, num_records + 1):
                service_date = date(2023, 1, 1) + timedelta(days=np.random.randint(0, 365))

                claim = ClaimRecord(
                    claim_id=f"CLM{i:06d}",
                    patient_id=f"PAT{np.random.randint(1, 501):05d}",
                    provider_id=f"PRV{np.random.randint(1, 51):03d}",
                    service_date=service_date,
                    diagnosis_code=np.random.choice(diagnosis_codes),
                    procedure_code=np.random.choice(procedure_codes),
                    claim_amount=round(np.random.gamma(2, 100), 2),
                    claim_status=np.random.choice(claim_statuses, p=[0.8, 0.15, 0.05]),
                    service_year=service_date.year,
                    service_month=service_date.month,
                    service_quarter=(service_date.month - 1) // 3 + 1,
                    risk_score=np.random.randint(1, 11),
                    is_valid='true',
                    data_source='sample_generator'
                )
                session.add(claim)

            session.commit()
            logger.info("Sample data created successfully",
                       providers=len(providers),
                       patients=len(patients),
                       claims=num_records)

    except Exception as e:
        logger.error("Failed to create sample data", error=str(e))
        raise


def test_database_connection(db_manager: DatabaseManager) -> None:
    """Test database connection and basic queries."""
    logger.info("Testing database connection")

    try:
        if db_manager.test_connection():
            logger.info("Database connection test passed")

            # Test sample queries
            with db_manager.get_session() as session:
                from healthcare_analytics.models.claims import ClaimRecord, Patient, Provider

                # Count records
                claims_count = session.query(ClaimRecord).count()
                patients_count = session.query(Patient).count()
                providers_count = session.query(Provider).count()

                logger.info("Database record counts",
                           claims=claims_count,
                           patients=patients_count,
                           providers=providers_count)
        else:
            logger.error("Database connection test failed")

    except Exception as e:
        logger.error("Database connection test error", error=str(e))
        raise


def main():
    """Main function to initialize the database."""
    parser = argparse.ArgumentParser(description='Initialize healthcare analytics database')
    parser.add_argument('--config', '-c', help='Configuration file path')
    parser.add_argument('--drop-existing', action='store_true', help='Drop existing tables before creating')
    parser.add_argument('--sample-records', type=int, default=1000, help='Number of sample records to create')
    parser.add_argument('--skip-sample-data', action='store_true', help='Skip creating sample data')

    args = parser.parse_args()

    try:
        # Load configuration
        config = Config(args.config)

        # Configure logging
        configure_logging(config)

        logger.info("Starting database initialization")

        # Create database if needed
        create_database_if_not_exists(config)

        # Initialize database manager
        db_manager = DatabaseManager(config)

        # Drop existing tables if requested
        if args.drop_existing:
            logger.info("Dropping existing tables")
            Base.metadata.drop_all(db_manager.engine)

        # Create tables
        create_tables(db_manager)

        # Insert reference data
        insert_reference_data(db_manager)

        # Create sample data if not skipped
        if not args.skip_sample_data:
            create_sample_data(db_manager, args.sample_records)

        # Test connection
        test_database_connection(db_manager)

        logger.info("Database initialization completed successfully")

    except Exception as e:
        logger.error("Database initialization failed", error=str(e))
        sys.exit(1)
    finally:
        if 'db_manager' in locals():
            db_manager.close()


if __name__ == '__main__':
    main()