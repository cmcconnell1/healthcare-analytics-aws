"""AWS Glue integration for healthcare data processing pipelines."""

from typing import Dict, Any, List, Optional
from dataclasses import dataclass
import boto3
import json
import structlog
from botocore.exceptions import ClientError

logger = structlog.get_logger(__name__)


@dataclass
class GlueJobResult:
    """Result of AWS Glue job execution."""
    job_name: str
    job_run_id: str
    status: str
    execution_time: Optional[float] = None
    error_message: Optional[str] = None


class GlueManager:
    """Manages AWS Glue jobs for healthcare data processing."""

    def __init__(self, aws_config: Dict[str, Any]):
        """Initialize Glue manager with AWS configuration."""
        self.aws_config = aws_config
        self.region = aws_config.get('region', 'us-east-1')

        # Initialize AWS clients
        self.glue_client = boto3.client('glue', region_name=self.region)
        self.s3_client = boto3.client('s3', region_name=self.region)

    def create_healthcare_etl_job(self, job_name: str) -> Dict[str, Any]:
        """Create AWS Glue ETL job for healthcare data processing."""
        logger.info("Creating Glue ETL job", job_name=job_name)

        job_definition = {
            'Name': job_name,
            'Role': self.aws_config.get('glue_role_arn', 'arn:aws:iam::123456789012:role/GlueServiceRole'),
            'Command': {
                'Name': 'glueetl',
                'ScriptLocation': f"s3://{self.aws_config.get('scripts_bucket', 'healthcare-glue-scripts')}/{job_name}.py",
                'PythonVersion': '3'
            },
            'DefaultArguments': {
                '--job-language': 'python',
                '--job-bookmark-option': 'job-bookmark-enable',
                '--enable-metrics': '',
                '--enable-continuous-cloudwatch-log': 'true',
                '--enable-spark-ui': 'true',
                '--spark-event-logs-path': f"s3://{self.aws_config.get('logs_bucket', 'healthcare-spark-logs')}/",
                '--TempDir': f"s3://{self.aws_config.get('temp_bucket', 'healthcare-temp')}/glue-temp/"
            },
            'MaxRetries': 2,
            'Timeout': 60,  # 1 hour timeout
            'GlueVersion': '4.0',
            'NumberOfWorkers': 10,
            'WorkerType': 'G.1X',
            'Tags': {
                'Environment': self.aws_config.get('environment', 'development'),
                'Project': 'HealthcareAnalytics',
                'Owner': 'DataEngineering'
            }
        }

        try:
            response = self.glue_client.create_job(**job_definition)
            logger.info("Glue job created successfully", job_name=job_name)
            return response
        except ClientError as e:
            logger.error("Failed to create Glue job", job_name=job_name, error=str(e))
            raise

    def generate_claims_processing_script(self) -> str:
        """Generate Glue script for claims data processing."""
        script = '''
import sys
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from awsglue.context import GlueContext
from awsglue.job import Job
from pyspark.sql import functions as F
from pyspark.sql.types import *

args = getResolvedOptions(sys.argv, ['JOB_NAME', 'INPUT_PATH', 'OUTPUT_PATH'])

sc = SparkContext()
glueContext = GlueContext(sc)
spark = glueContext.spark_session
job = Job(glueContext)
job.init(args['JOB_NAME'], args)

# Define schema for claims data
claims_schema = StructType([
    StructField("claim_id", StringType(), True),
    StructField("patient_id", StringType(), True),
    StructField("provider_id", StringType(), True),
    StructField("service_date", DateType(), True),
    StructField("diagnosis_code", StringType(), True),
    StructField("procedure_code", StringType(), True),
    StructField("claim_amount", DecimalType(10, 2), True),
    StructField("claim_status", StringType(), True)
])

# Read claims data
input_df = spark.read.option("header", "true").schema(claims_schema).csv(args['INPUT_PATH'])

# Data validation and cleaning
validated_df = input_df.filter(
    (F.col("claim_amount") > 0) &
    (F.col("claim_amount") < 1000000) &
    (F.col("claim_id").isNotNull()) &
    (F.col("patient_id").isNotNull())
)

# Add derived columns
enriched_df = validated_df.withColumn(
    "service_year", F.year(F.col("service_date"))
).withColumn(
    "service_month", F.month(F.col("service_date"))
).withColumn(
    "amount_category",
    F.when(F.col("claim_amount") < 100, "Low")
     .when(F.col("claim_amount") < 500, "Medium")
     .when(F.col("claim_amount") < 1000, "High")
     .otherwise("Very High")
)

# Calculate risk scores
risk_df = enriched_df.withColumn(
    "risk_score",
    F.when(F.col("diagnosis_code").isin("E11.9", "I10"), 5)
     .when(F.col("claim_amount") > 1000, 3)
     .otherwise(1)
)

# Write processed data to S3
risk_df.write.mode("overwrite").option("compression", "snappy").parquet(args['OUTPUT_PATH'])

job.commit()
'''
        return script

    def create_data_catalog_database(self, database_name: str) -> Dict[str, Any]:
        """Create Glue Data Catalog database."""
        logger.info("Creating Glue database", database_name=database_name)

        try:
            response = self.glue_client.create_database(
                DatabaseInput={
                    'Name': database_name,
                    'Description': 'Healthcare analytics data catalog database',
                    'Parameters': {
                        'created_by': 'healthcare-analytics-pipeline',
                        'environment': self.aws_config.get('environment', 'development')
                    }
                }
            )
            logger.info("Glue database created successfully", database_name=database_name)
            return response
        except ClientError as e:
            if e.response['Error']['Code'] == 'AlreadyExistsException':
                logger.info("Glue database already exists", database_name=database_name)
                return {'DatabaseName': database_name}
            else:
                logger.error("Failed to create Glue database", database_name=database_name, error=str(e))
                raise

    def create_claims_table(self, database_name: str, table_name: str, s3_location: str) -> Dict[str, Any]:
        """Create Glue table for claims data."""
        logger.info("Creating Glue table", database_name=database_name, table_name=table_name)

        table_input = {
            'Name': table_name,
            'StorageDescriptor': {
                'Columns': [
                    {'Name': 'claim_id', 'Type': 'string'},
                    {'Name': 'patient_id', 'Type': 'string'},
                    {'Name': 'provider_id', 'Type': 'string'},
                    {'Name': 'service_date', 'Type': 'date'},
                    {'Name': 'diagnosis_code', 'Type': 'string'},
                    {'Name': 'procedure_code', 'Type': 'string'},
                    {'Name': 'claim_amount', 'Type': 'decimal(10,2)'},
                    {'Name': 'claim_status', 'Type': 'string'},
                    {'Name': 'service_year', 'Type': 'int'},
                    {'Name': 'service_month', 'Type': 'int'},
                    {'Name': 'amount_category', 'Type': 'string'},
                    {'Name': 'risk_score', 'Type': 'int'}
                ],
                'Location': s3_location,
                'InputFormat': 'org.apache.hadoop.mapred.TextInputFormat',
                'OutputFormat': 'org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat',
                'SerdeInfo': {
                    'SerializationLibrary': 'org.apache.hadoop.hive.serde2.lazy.LazySimpleSerDe',
                    'Parameters': {
                        'field.delim': ',',
                        'skip.header.line.count': '1'
                    }
                }
            },
            'PartitionKeys': [
                {'Name': 'year', 'Type': 'string'},
                {'Name': 'month', 'Type': 'string'}
            ],
            'TableType': 'EXTERNAL_TABLE',
            'Parameters': {
                'classification': 'csv',
                'typeOfData': 'file',
                'has_encrypted_data': 'false'
            }
        }

        try:
            response = self.glue_client.create_table(
                DatabaseName=database_name,
                TableInput=table_input
            )
            logger.info("Glue table created successfully",
                       database_name=database_name,
                       table_name=table_name)
            return response
        except ClientError as e:
            logger.error("Failed to create Glue table",
                        database_name=database_name,
                        table_name=table_name,
                        error=str(e))
            raise

    def run_glue_job(self, job_name: str, job_arguments: Dict[str, str]) -> GlueJobResult:
        """Run AWS Glue job with specified arguments."""
        logger.info("Starting Glue job", job_name=job_name)

        try:
            response = self.glue_client.start_job_run(
                JobName=job_name,
                Arguments=job_arguments
            )

            job_run_id = response['JobRunId']
            logger.info("Glue job started", job_name=job_name, job_run_id=job_run_id)

            return GlueJobResult(
                job_name=job_name,
                job_run_id=job_run_id,
                status='RUNNING'
            )

        except ClientError as e:
            logger.error("Failed to start Glue job", job_name=job_name, error=str(e))
            return GlueJobResult(
                job_name=job_name,
                job_run_id='',
                status='FAILED',
                error_message=str(e)
            )

    def get_job_status(self, job_name: str, job_run_id: str) -> GlueJobResult:
        """Get status of running Glue job."""
        try:
            response = self.glue_client.get_job_run(
                JobName=job_name,
                RunId=job_run_id
            )

            job_run = response['JobRun']
            status = job_run['JobRunState']

            execution_time = None
            if 'StartedOn' in job_run and 'CompletedOn' in job_run:
                execution_time = (job_run['CompletedOn'] - job_run['StartedOn']).total_seconds()

            error_message = None
            if status == 'FAILED' and 'ErrorMessage' in job_run:
                error_message = job_run['ErrorMessage']

            return GlueJobResult(
                job_name=job_name,
                job_run_id=job_run_id,
                status=status,
                execution_time=execution_time,
                error_message=error_message
            )

        except ClientError as e:
            logger.error("Failed to get job status",
                        job_name=job_name,
                        job_run_id=job_run_id,
                        error=str(e))
            return GlueJobResult(
                job_name=job_name,
                job_run_id=job_run_id,
                status='UNKNOWN',
                error_message=str(e)
            )

    def setup_healthcare_data_pipeline(self) -> Dict[str, Any]:
        """Set up complete healthcare data pipeline in AWS Glue."""
        logger.info("Setting up healthcare data pipeline")

        results = {}

        try:
            # Create database
            database_name = 'healthcare_analytics'
            results['database'] = self.create_data_catalog_database(database_name)

            # Create claims processing job
            job_name = 'healthcare_claims_etl'
            results['etl_job'] = self.create_healthcare_etl_job(job_name)

            # Upload Glue script to S3
            script_content = self.generate_claims_processing_script()
            results['script_upload'] = self._upload_script_to_s3(job_name, script_content)

            # Create claims table
            table_name = 'claims_processed'
            s3_location = f"s3://{self.aws_config.get('data_bucket', 'healthcare-data')}/processed/claims/"
            results['claims_table'] = self.create_claims_table(database_name, table_name, s3_location)

            logger.info("Healthcare data pipeline setup completed successfully")
            return results

        except Exception as e:
            logger.error("Failed to setup healthcare data pipeline", error=str(e))
            raise

    def _upload_script_to_s3(self, job_name: str, script_content: str) -> Dict[str, Any]:
        """Upload Glue script to S3."""
        bucket_name = self.aws_config.get('scripts_bucket', 'healthcare-glue-scripts')
        key = f"{job_name}.py"

        try:
            self.s3_client.put_object(
                Bucket=bucket_name,
                Key=key,
                Body=script_content.encode('utf-8'),
                ContentType='text/x-python'
            )
            logger.info("Glue script uploaded to S3", bucket=bucket_name, key=key)
            return {'bucket': bucket_name, 'key': key}
        except ClientError as e:
            logger.error("Failed to upload script to S3", bucket=bucket_name, key=key, error=str(e))
            raise