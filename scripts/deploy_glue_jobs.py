#!/usr/bin/env python3
"""Deploy AWS Glue jobs for healthcare analytics."""

import sys
import argparse
from pathlib import Path
from healthcare_analytics.utils.config import Config
from healthcare_analytics.utils.logger import configure_logging, get_logger
from healthcare_analytics.aws.glue_manager import GlueManager

# Add project root to path
project_root = Path(__file__).parent.parent
sys.path.insert(0, str(project_root))

logger = get_logger(__name__)


def deploy_glue_jobs(config: Config, environment: str, force_update: bool = False) -> None:
    """Deploy Glue jobs for the specified environment."""
    logger.info("Starting Glue job deployment", environment=environment)

    try:
        # Initialize Glue manager
        glue_manager = GlueManager(config.aws_config)

        # Job configurations for different environments
        job_configs = {
            "development": {
                "claims_etl": {
                    "worker_type": "G.1X",
                    "number_of_workers": 2,
                    "timeout": 30
                },
                "patient_analytics": {
                    "worker_type": "G.1X",
                    "number_of_workers": 2,
                    "timeout": 30
                }
            },
            "staging": {
                "claims_etl": {
                    "worker_type": "G.1X",
                    "number_of_workers": 5,
                    "timeout": 60
                },
                "patient_analytics": {
                    "worker_type": "G.1X",
                    "number_of_workers": 5,
                    "timeout": 60
                }
            },
            "production": {
                "claims_etl": {
                    "worker_type": "G.2X",
                    "number_of_workers": 10,
                    "timeout": 120
                },
                "patient_analytics": {
                    "worker_type": "G.2X",
                    "number_of_workers": 10,
                    "timeout": 120
                }
            }
        }

        env_config = job_configs.get(environment, job_configs["development"])

        # Deploy each job
        for job_name, job_config in env_config.items():
            full_job_name = f"healthcare-{job_name}-{environment}"

            try:
                logger.info("Deploying Glue job", job_name=full_job_name)

                # Check if job exists
                try:
                    existing_job = glue_manager.glue_client.get_job(JobName=full_job_name)
                    job_exists = True
                    logger.info("Job already exists", job_name=full_job_name)
                except glue_manager.glue_client.exceptions.EntityNotFoundException:
                    job_exists = False
                    logger.info("Job does not exist, will create", job_name=full_job_name)

                if job_exists and not force_update:
                    logger.info("Skipping existing job (use --force to update)", job_name=full_job_name)
                    continue

                # Create or update job
                if job_exists:
                    # Update existing job
                    job_update = {
                        "JobName": full_job_name,
                        "JobUpdate": {
                            "Command": {
                                "Name": "glueetl",
                                "ScriptLocation": f"s3://{config.aws_config.get('scripts_bucket')}/{job_name}.py",
                                "PythonVersion": "3"
                            },
                            "DefaultArguments": {
                                "--job-language": "python",
                                "--job-bookmark-option": "job-bookmark-enable",
                                "--enable-metrics": "",
                                "--enable-continuous-cloudwatch-log": "true",
                                "--TempDir": f"s3://{config.aws_config.get('temp_bucket')}/glue-temp/"
                            },
                            "MaxRetries": 2,
                            "Timeout": job_config["timeout"],
                            "GlueVersion": "4.0",
                            "NumberOfWorkers": job_config["number_of_workers"],
                            "WorkerType": job_config["worker_type"]
                        }
                    }
                    glue_manager.glue_client.update_job(**job_update)
                    logger.info("Job updated successfully", job_name=full_job_name)
                else:
                    # Create new job
                    job_definition = {
                        "Name": full_job_name,
                        "Role": config.aws_config.get("glue_role_arn"),
                        "Command": {
                            "Name": "glueetl",
                            "ScriptLocation": f"s3://{config.aws_config.get('scripts_bucket')}/{job_name}.py",
                            "PythonVersion": "3"
                        },
                        "DefaultArguments": {
                            "--job-language": "python",
                            "--job-bookmark-option": "job-bookmark-enable",
                            "--enable-metrics": "",
                            "--enable-continuous-cloudwatch-log": "true",
                            "--TempDir": f"s3://{config.aws_config.get('temp_bucket')}/glue-temp/"
                        },
                        "MaxRetries": 2,
                        "Timeout": job_config["timeout"],
                        "GlueVersion": "4.0",
                        "NumberOfWorkers": job_config["number_of_workers"],
                        "WorkerType": job_config["worker_type"],
                        "Tags": {
                            "Environment": environment,
                            "Project": "HealthcareAnalytics",
                            "Owner": "DataEngineering"
                        }
                    }
                    glue_manager.glue_client.create_job(**job_definition)
                    logger.info("Job created successfully", job_name=full_job_name)

            except Exception as e:
                logger.error("Failed to deploy job", job_name=full_job_name, error=str(e))
                raise

        logger.info("All Glue jobs deployed successfully", environment=environment)

    except Exception as e:
        logger.error("Glue job deployment failed", environment=environment, error=str(e))
        raise


def validate_environment(environment: str) -> None:
    """Validate deployment environment."""
    valid_environments = ["development", "staging", "production"]
    if environment not in valid_environments:
        raise ValueError(f"Invalid environment: {environment}. Must be one of: {valid_environments}")


def main():
    """Main function to deploy Glue jobs."""
    parser = argparse.ArgumentParser(description="Deploy AWS Glue jobs for healthcare analytics")
    parser.add_argument("--environment", "-e", required=True,
                       choices=["development", "staging", "production"],
                       help="Deployment environment")
    parser.add_argument("--config", "-c", help="Configuration file path")
    parser.add_argument("--force", action="store_true",
                       help="Force update existing jobs")
    parser.add_argument("--dry-run", action="store_true",
                       help="Show what would be deployed without making changes")

    args = parser.parse_args()

    try:
        # Validate environment
        validate_environment(args.environment)

        # Load configuration
        config = Config(args.config)

        # Update config for specific environment
        config.set("environment", args.environment)

        # Configure logging
        configure_logging(config)

        logger.info("Starting Glue deployment script",
                   environment=args.environment,
                   force_update=args.force,
                   dry_run=args.dry_run)

        if args.dry_run:
            logger.info("DRY RUN MODE: No changes will be made")
            logger.info("Would deploy jobs for environment", environment=args.environment)

            job_configs = {
                "development": ["claims_etl", "patient_analytics"],
                "staging": ["claims_etl", "patient_analytics"],
                "production": ["claims_etl", "patient_analytics"]
            }

            for job_name in job_configs.get(args.environment, []):
                full_job_name = f"healthcare-{job_name}-{args.environment}"
                logger.info("Would deploy job", job_name=full_job_name)

            logger.info("DRY RUN completed")
            return

        # Deploy Glue jobs
        deploy_glue_jobs(config, args.environment, args.force)

        logger.info("Glue deployment completed successfully")

    except Exception as e:
        logger.error("Glue deployment failed", error=str(e))
        sys.exit(1)


if __name__ == "__main__":
    main()