"""AWS Athena integration for healthcare data querying and analysis."""

from typing import Dict, Any, List, Optional
from dataclasses import dataclass
import boto3
import time
import structlog
from botocore.exceptions import ClientError

logger = structlog.get_logger(__name__)


@dataclass
class QueryResult:
    """Result of Athena query execution."""
    query_execution_id: str
    status: str
    data_scanned_bytes: Optional[int] = None
    execution_time_ms: Optional[int] = None
    result_location: Optional[str] = None
    error_message: Optional[str] = None


class AthenaManager:
    """Manages AWS Athena queries for healthcare data analysis."""

    def __init__(self, aws_config: Dict[str, Any]):
        """Initialize Athena manager with AWS configuration."""
        self.aws_config = aws_config
        self.region = aws_config.get('region', 'us-east-1')
        self.athena_client = boto3.client('athena', region_name=self.region)
        self.s3_client = boto3.client('s3', region_name=self.region)

        self.database_name = aws_config.get('athena_database', 'healthcare_analytics')
        self.results_bucket = aws_config.get('athena_results_bucket', 'healthcare-athena-results')
        self.workgroup = aws_config.get('athena_workgroup', 'healthcare-analytics-workgroup')

    def create_workgroup(self) -> Dict[str, Any]:
        """Create Athena workgroup for healthcare analytics."""
        logger.info("Creating Athena workgroup", workgroup=self.workgroup)

        workgroup_config = {
            'Name': self.workgroup,
            'Description': 'Healthcare analytics workgroup for data processing',
            'Configuration': {
                'ResultConfigurationUpdates': {
                    'OutputLocation': f's3://{self.results_bucket}/query-results/',
                    'EncryptionConfiguration': {
                        'EncryptionOption': 'SSE_S3'
                    }
                },
                'EnforceWorkGroupConfiguration': True,
                'PublishCloudWatchMetrics': True,
                'BytesScannedCutoffPerQuery': 1073741824,  # 1GB limit
                'RequesterPaysEnabled': False
            },
            'Tags': [
                {'Key': 'Environment', 'Value': self.aws_config.get('environment', 'development')},
                {'Key': 'Project', 'Value': 'HealthcareAnalytics'},
                {'Key': 'Owner', 'Value': 'DataEngineering'}
            ]
        }

        try:
            response = self.athena_client.create_work_group(**workgroup_config)
            logger.info("Athena workgroup created successfully", workgroup=self.workgroup)
            return response
        except ClientError as e:
            if e.response['Error']['Code'] == 'InvalidRequestException':
                logger.info("Athena workgroup already exists", workgroup=self.workgroup)
                return {'WorkGroup': self.workgroup}
            else:
                logger.error("Failed to create Athena workgroup", workgroup=self.workgroup, error=str(e))
                raise

    def execute_query(self, query: str, wait_for_completion: bool = True) -> QueryResult:
        """Execute SQL query in Athena."""
        logger.info("Executing Athena query")

        try:
            response = self.athena_client.start_query_execution(
                QueryString=query,
                QueryExecutionContext={'Database': self.database_name},
                WorkGroup=self.workgroup
            )

            query_execution_id = response['QueryExecutionId']
            logger.info("Query started", query_execution_id=query_execution_id)

            if wait_for_completion:
                return self._wait_for_query_completion(query_execution_id)
            else:
                return QueryResult(
                    query_execution_id=query_execution_id,
                    status='RUNNING'
                )

        except ClientError as e:
            logger.error("Failed to execute query", error=str(e))
            return QueryResult(
                query_execution_id='',
                status='FAILED',
                error_message=str(e)
            )

    def _wait_for_query_completion(self, query_execution_id: str, max_wait_seconds: int = 300) -> QueryResult:
        """Wait for query completion and return results."""
        start_time = time.time()

        while time.time() - start_time < max_wait_seconds:
            try:
                response = self.athena_client.get_query_execution(QueryExecutionId=query_execution_id)
                execution = response['QueryExecution']
                status = execution['Status']['State']

                if status in ['SUCCEEDED', 'FAILED', 'CANCELLED']:
                    return self._parse_query_result(execution)

                time.sleep(2)  # Wait 2 seconds before checking again

            except ClientError as e:
                logger.error("Error checking query status", query_execution_id=query_execution_id, error=str(e))
                return QueryResult(
                    query_execution_id=query_execution_id,
                    status='FAILED',
                    error_message=str(e)
                )

        # Timeout reached
        logger.warning("Query execution timeout", query_execution_id=query_execution_id)
        return QueryResult(
            query_execution_id=query_execution_id,
            status='TIMEOUT',
            error_message='Query execution timeout'
        )

    def _parse_query_result(self, execution: Dict[str, Any]) -> QueryResult:
        """Parse Athena query execution result."""
        status = execution['Status']['State']
        query_execution_id = execution['QueryExecutionId']

        result = QueryResult(
            query_execution_id=query_execution_id,
            status=status
        )

        if 'Statistics' in execution:
            stats = execution['Statistics']
            result.data_scanned_bytes = stats.get('DataScannedInBytes')
            result.execution_time_ms = stats.get('EngineExecutionTimeInMillis')

        if 'ResultConfiguration' in execution:
            result.result_location = execution['ResultConfiguration'].get('OutputLocation')

        if status == 'FAILED' and 'StateChangeReason' in execution['Status']:
            result.error_message = execution['Status']['StateChangeReason']

        return result

    def get_claims_summary_query(self) -> str:
        """Generate query for claims summary analytics."""
        return """
        SELECT
            service_year,
            service_month,
            COUNT(*) as total_claims,
            SUM(claim_amount) as total_amount,
            AVG(claim_amount) as avg_amount,
            COUNT(DISTINCT patient_id) as unique_patients,
            COUNT(DISTINCT provider_id) as unique_providers,
            SUM(CASE WHEN claim_status = 'PAID' THEN 1 ELSE 0 END) as paid_claims,
            SUM(CASE WHEN claim_status = 'DENIED' THEN 1 ELSE 0 END) as denied_claims,
            AVG(risk_score) as avg_risk_score
        FROM claims_processed
        WHERE service_year >= 2023
        GROUP BY service_year, service_month
        ORDER BY service_year, service_month;
        """

    def get_high_risk_patients_query(self) -> str:
        """Generate query for high-risk patient identification."""
        return """
        SELECT
            patient_id,
            COUNT(*) as claim_count,
            SUM(claim_amount) as total_amount,
            AVG(risk_score) as avg_risk_score,
            COUNT(DISTINCT diagnosis_code) as unique_diagnoses,
            MAX(service_date) as last_service_date,
            CASE
                WHEN AVG(risk_score) >= 8 THEN 'Critical'
                WHEN AVG(risk_score) >= 5 THEN 'High'
                WHEN AVG(risk_score) >= 3 THEN 'Medium'
                ELSE 'Low'
            END as risk_category
        FROM claims_processed
        WHERE service_date >= current_date - interval '12' month
        GROUP BY patient_id
        HAVING AVG(risk_score) >= 5
        ORDER BY avg_risk_score DESC, total_amount DESC
        LIMIT 1000;
        """

    def get_provider_performance_query(self) -> str:
        """Generate query for provider performance analysis."""
        return """
        SELECT
            provider_id,
            COUNT(*) as total_claims,
            SUM(claim_amount) as total_revenue,
            AVG(claim_amount) as avg_claim_amount,
            COUNT(DISTINCT patient_id) as unique_patients,
            SUM(CASE WHEN claim_status = 'PAID' THEN 1 ELSE 0 END) / COUNT(*) * 100 as payment_rate,
            AVG(risk_score) as avg_patient_risk,
            COUNT(DISTINCT diagnosis_code) as diagnosis_diversity
        FROM claims_processed
        WHERE service_date >= current_date - interval '6' month
        GROUP BY provider_id
        HAVING COUNT(*) >= 50  -- Providers with at least 50 claims
        ORDER BY total_revenue DESC;
        """

    def get_diagnosis_trends_query(self) -> str:
        """Generate query for diagnosis code trend analysis."""
        return """
        WITH monthly_diagnosis AS (
            SELECT
                diagnosis_code,
                service_year,
                service_month,
                COUNT(*) as claim_count,
                SUM(claim_amount) as total_amount,
                COUNT(DISTINCT patient_id) as unique_patients
            FROM claims_processed
            WHERE service_date >= current_date - interval '24' month
            GROUP BY diagnosis_code, service_year, service_month
        ),
        diagnosis_growth AS (
            SELECT
                diagnosis_code,
                service_year,
                service_month,
                claim_count,
                LAG(claim_count, 1) OVER (
                    PARTITION BY diagnosis_code
                    ORDER BY service_year, service_month
                ) as prev_month_count,
                CASE
                    WHEN LAG(claim_count, 1) OVER (
                        PARTITION BY diagnosis_code
                        ORDER BY service_year, service_month
                    ) > 0 THEN
                        (claim_count - LAG(claim_count, 1) OVER (
                            PARTITION BY diagnosis_code
                            ORDER BY service_year, service_month
                        )) * 100.0 / LAG(claim_count, 1) OVER (
                            PARTITION BY diagnosis_code
                            ORDER BY service_year, service_month
                        )
                    ELSE NULL
                END as month_over_month_growth
            FROM monthly_diagnosis
        )
        SELECT
            diagnosis_code,
            AVG(month_over_month_growth) as avg_monthly_growth,
            SUM(claim_count) as total_claims_24m,
            COUNT(DISTINCT concat(service_year, '-', service_month)) as months_active
        FROM diagnosis_growth
        WHERE month_over_month_growth IS NOT NULL
        GROUP BY diagnosis_code
        HAVING COUNT(DISTINCT concat(service_year, '-', service_month)) >= 12
        ORDER BY avg_monthly_growth DESC;
        """

    def run_healthcare_analytics_queries(self) -> Dict[str, QueryResult]:
        """Run comprehensive healthcare analytics queries."""
        logger.info("Running healthcare analytics queries")

        queries = {
            'claims_summary': self.get_claims_summary_query(),
            'high_risk_patients': self.get_high_risk_patients_query(),
            'provider_performance': self.get_provider_performance_query(),
            'diagnosis_trends': self.get_diagnosis_trends_query()
        }

        results = {}
        for query_name, query_sql in queries.items():
            logger.info("Executing query", query_name=query_name)
            result = self.execute_query(query_sql)
            results[query_name] = result

            if result.status == 'SUCCEEDED':
                logger.info("Query completed successfully",
                           query_name=query_name,
                           execution_time_ms=result.execution_time_ms,
                           data_scanned_bytes=result.data_scanned_bytes)
            else:
                logger.error("Query failed",
                            query_name=query_name,
                            error=result.error_message)

        return results

    def create_view_for_patient_risk_stratification(self) -> QueryResult:
        """Create Athena view for patient risk stratification."""
        view_query = """
        CREATE OR REPLACE VIEW patient_risk_stratification AS
        SELECT
            patient_id,
            COUNT(*) as total_claims,
            SUM(claim_amount) as total_cost,
            AVG(claim_amount) as avg_claim_cost,
            MAX(service_date) as last_service_date,
            MIN(service_date) as first_service_date,
            COUNT(DISTINCT diagnosis_code) as unique_diagnoses,
            COUNT(DISTINCT provider_id) as unique_providers,
            AVG(risk_score) as avg_risk_score,
            CASE
                WHEN AVG(risk_score) >= 8 THEN 'Critical Risk'
                WHEN AVG(risk_score) >= 6 THEN 'High Risk'
                WHEN AVG(risk_score) >= 4 THEN 'Medium Risk'
                WHEN AVG(risk_score) >= 2 THEN 'Low Risk'
                ELSE 'Minimal Risk'
            END as risk_tier,
            CASE
                WHEN SUM(claim_amount) >= 50000 THEN 'High Cost'
                WHEN SUM(claim_amount) >= 20000 THEN 'Medium Cost'
                WHEN SUM(claim_amount) >= 5000 THEN 'Low Cost'
                ELSE 'Minimal Cost'
            END as cost_tier
        FROM claims_processed
        WHERE service_date >= current_date - interval '12' month
        GROUP BY patient_id;
        """

        logger.info("Creating patient risk stratification view")
        return self.execute_query(view_query)

    def get_cost_per_diagnosis_analysis(self) -> QueryResult:
        """Generate cost per diagnosis analysis query."""
        query = """
        WITH diagnosis_stats AS (
            SELECT
                diagnosis_code,
                COUNT(*) as claim_count,
                SUM(claim_amount) as total_cost,
                AVG(claim_amount) as avg_cost,
                STDDEV(claim_amount) as cost_stddev,
                PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY claim_amount) as median_cost,
                PERCENTILE_CONT(0.9) WITHIN GROUP (ORDER BY claim_amount) as p90_cost,
                COUNT(DISTINCT patient_id) as unique_patients,
                COUNT(DISTINCT provider_id) as unique_providers
            FROM claims_processed
            WHERE service_date >= current_date - interval '12' month
            GROUP BY diagnosis_code
            HAVING COUNT(*) >= 100  -- Focus on common diagnoses
        )
        SELECT
            diagnosis_code,
            claim_count,
            total_cost,
            avg_cost,
            median_cost,
            p90_cost,
            cost_stddev,
            unique_patients,
            unique_providers,
            total_cost / claim_count as cost_per_claim,
            total_cost / unique_patients as cost_per_patient,
            RANK() OVER (ORDER BY total_cost DESC) as total_cost_rank,
            RANK() OVER (ORDER BY avg_cost DESC) as avg_cost_rank
        FROM diagnosis_stats
        ORDER BY total_cost DESC;
        """

        logger.info("Executing cost per diagnosis analysis")
        return self.execute_query(query)