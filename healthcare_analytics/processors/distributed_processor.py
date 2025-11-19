"""Distributed data processing with Dask for scalable healthcare analytics."""

from typing import Dict, Any, List, Optional, Callable
from dataclasses import dataclass
import pandas as pd
import dask.dataframe as dd
import dask
from dask.distributed import Client, as_completed
from dask import delayed
import numpy as np
import structlog
from healthcare_analytics.utils.config import Config

logger = structlog.get_logger(__name__)


@dataclass
class ProcessingResult:
    """Result of distributed processing operation."""
    success: bool
    total_partitions: int
    processed_partitions: int
    total_records: int
    execution_time_seconds: float
    error_message: Optional[str] = None
    metadata: Optional[Dict[str, Any]] = None


class DistributedProcessor:
    """Handles large-scale distributed processing of healthcare data."""

    def __init__(self, config: Config, cluster_address: Optional[str] = None):
        """Initialize distributed processor."""
        self.config = config
        self.cluster_address = cluster_address
        self.client: Optional[Client] = None

    def connect_to_cluster(self) -> None:
        """Connect to Dask cluster."""
        try:
            if self.cluster_address:
                self.client = Client(self.cluster_address)
                logger.info("Connected to Dask cluster", address=self.cluster_address)
            else:
                # Start local cluster
                self.client = Client(
                    n_workers=self.config.processing_config.get('n_workers', 4),
                    threads_per_worker=self.config.processing_config.get('threads_per_worker', 2),
                    memory_limit=self.config.processing_config.get('memory_limit', '4GB')
                )
                logger.info("Started local Dask cluster")

            logger.info("Cluster dashboard available", dashboard_link=self.client.dashboard_link)

        except Exception as e:
            logger.error("Failed to connect to Dask cluster", error=str(e))
            raise

    def close_cluster(self) -> None:
        """Close Dask cluster connection."""
        if self.client:
            self.client.close()
            logger.info("Dask cluster connection closed")

    def process_large_claims_dataset(self, input_path: str, output_path: str,
                                   chunk_size: int = 100000) -> ProcessingResult:
        """Process large claims dataset with distributed computing."""
        logger.info("Starting distributed claims processing",
                   input_path=input_path,
                   output_path=output_path)

        start_time = pd.Timestamp.now()

        try:
            # Read data as Dask DataFrame
            df = dd.read_csv(
                input_path,
                dtype={
                    'claim_id': 'object',
                    'patient_id': 'object',
                    'provider_id': 'object',
                    'diagnosis_code': 'object',
                    'procedure_code': 'object',
                    'claim_amount': 'float64',
                    'claim_status': 'object'
                },
                parse_dates=['service_date'],
                blocksize=f"{chunk_size // 1000}MB"  # Adjust blocksize based on chunk_size
            )

            logger.info("Data loaded as Dask DataFrame", partitions=df.npartitions)

            # Apply transformations
            processed_df = self._apply_distributed_transformations(df)

            # Compute and save results
            processed_df.to_parquet(
                output_path,
                engine='pyarrow',
                compression='snappy'
            )

            # Get final statistics
            total_records = len(processed_df)
            execution_time = (pd.Timestamp.now() - start_time).total_seconds()

            logger.info("Distributed processing completed",
                       total_records=total_records,
                       execution_time=execution_time)

            return ProcessingResult(
                success=True,
                total_partitions=df.npartitions,
                processed_partitions=df.npartitions,
                total_records=total_records,
                execution_time_seconds=execution_time
            )

        except Exception as e:
            execution_time = (pd.Timestamp.now() - start_time).total_seconds()
            logger.error("Distributed processing failed", error=str(e))

            return ProcessingResult(
                success=False,
                total_partitions=0,
                processed_partitions=0,
                total_records=0,
                execution_time_seconds=execution_time,
                error_message=str(e)
            )

    def _apply_distributed_transformations(self, df: dd.DataFrame) -> dd.DataFrame:
        """Apply data transformations using Dask operations."""
        logger.info("Applying distributed transformations")

        # Data validation
        df = df.dropna(subset=['claim_id', 'patient_id', 'claim_amount'])
        df = df[df['claim_amount'] > 0]
        df = df[df['claim_amount'] < 1000000]

        # Feature engineering
        df['service_year'] = df['service_date'].dt.year
        df['service_month'] = df['service_date'].dt.month
        df['service_quarter'] = df['service_date'].dt.quarter

        # Amount categorization
        df['amount_category'] = df['claim_amount'].map_partitions(
            lambda x: pd.cut(x, bins=[0, 100, 500, 1000, float('inf')],
                           labels=['Low', 'Medium', 'High', 'Very High']),
            meta=('amount_category', 'category')
        )

        # Risk scoring
        df['risk_score'] = self._calculate_distributed_risk_score(df)

        # Add processing metadata
        df['processed_timestamp'] = pd.Timestamp.now()
        df['processing_version'] = '1.0'

        return df

    def _calculate_distributed_risk_score(self, df: dd.DataFrame) -> dd.Series:
        """Calculate risk scores using distributed operations."""
        def calculate_risk_partition(partition):
            """Calculate risk score for a partition."""
            risk_score = np.zeros(len(partition))

            # High-risk diagnosis codes
            high_risk_diagnoses = ['E11.9', 'I10']  # Diabetes, Hypertension
            risk_score += partition['diagnosis_code'].isin(high_risk_diagnoses).astype(int) * 2

            # Amount-based risk
            amount_threshold = partition['claim_amount'].quantile(0.9)
            risk_score += (partition['claim_amount'] > amount_threshold).astype(int) * 3

            # Provider volume risk (simplified)
            provider_counts = partition['provider_id'].value_counts()
            high_volume_providers = provider_counts[provider_counts > 100].index
            risk_score += partition['provider_id'].isin(high_volume_providers).astype(int) * 1

            return pd.Series(np.clip(risk_score, 0, 10), index=partition.index)

        return df.map_partitions(calculate_risk_partition, meta=('risk_score', 'int64'))

    def process_patient_cohort_analysis(self, claims_df: dd.DataFrame) -> Dict[str, Any]:
        """Perform distributed patient cohort analysis."""
        logger.info("Starting patient cohort analysis")

        # Group by patient and calculate metrics
        patient_metrics = claims_df.groupby('patient_id').agg({
            'claim_amount': ['sum', 'mean', 'count'],
            'risk_score': 'mean',
            'service_date': ['min', 'max'],
            'diagnosis_code': 'nunique',
            'provider_id': 'nunique'
        }).compute()

        # Flatten column names
        patient_metrics.columns = [
            'total_amount', 'avg_amount', 'claim_count',
            'avg_risk_score', 'first_service', 'last_service',
            'unique_diagnoses', 'unique_providers'
        ]

        # Define cohorts based on risk and utilization
        cohorts = self._define_patient_cohorts(patient_metrics)

        # Calculate cohort statistics
        cohort_stats = {}
        for cohort_name, cohort_patients in cohorts.items():
            cohort_data = patient_metrics.loc[patient_metrics.index.isin(cohort_patients)]
            cohort_stats[cohort_name] = {
                'patient_count': len(cohort_data),
                'total_spend': cohort_data['total_amount'].sum(),
                'avg_spend_per_patient': cohort_data['total_amount'].mean(),
                'avg_risk_score': cohort_data['avg_risk_score'].mean(),
                'avg_claims_per_patient': cohort_data['claim_count'].mean()
            }

        logger.info("Cohort analysis completed", cohorts_created=len(cohorts))
        return cohort_stats

    def _define_patient_cohorts(self, patient_metrics: pd.DataFrame) -> Dict[str, List[str]]:
        """Define patient cohorts based on metrics."""
        cohorts = {}

        # High-cost, high-risk cohort
        high_cost_high_risk = patient_metrics[
            (patient_metrics['total_amount'] > patient_metrics['total_amount'].quantile(0.8)) &
            (patient_metrics['avg_risk_score'] > 7)
        ]
        cohorts['High Cost High Risk'] = high_cost_high_risk.index.tolist()

        # High-utilization cohort
        high_utilization = patient_metrics[
            patient_metrics['claim_count'] > patient_metrics['claim_count'].quantile(0.9)
        ]
        cohorts['High Utilization'] = high_utilization.index.tolist()

        # Chronic condition cohort (multiple diagnoses)
        chronic_conditions = patient_metrics[
            patient_metrics['unique_diagnoses'] >= 5
        ]
        cohorts['Chronic Conditions'] = chronic_conditions.index.tolist()

        # Low-engagement cohort
        low_engagement = patient_metrics[
            (patient_metrics['claim_count'] <= 2) &
            (patient_metrics['avg_risk_score'] < 3)
        ]
        cohorts['Low Engagement'] = low_engagement.index.tolist()

        return cohorts

    def parallel_provider_analysis(self, claims_df: dd.DataFrame) -> Dict[str, Any]:
        """Perform parallel provider performance analysis."""
        logger.info("Starting parallel provider analysis")

        # Provider-level aggregations
        provider_metrics = claims_df.groupby('provider_id').agg({
            'claim_amount': ['sum', 'mean', 'count'],
            'patient_id': 'nunique',
            'risk_score': 'mean',
            'claim_status': lambda x: (x == 'PAID').sum() / len(x)  # Payment rate
        }).compute()

        # Flatten column names
        provider_metrics.columns = [
            'total_revenue', 'avg_claim_amount', 'total_claims',
            'unique_patients', 'avg_patient_risk', 'payment_rate'
        ]

        # Calculate efficiency metrics
        provider_metrics['revenue_per_patient'] = (
            provider_metrics['total_revenue'] / provider_metrics['unique_patients']
        )
        provider_metrics['claims_per_patient'] = (
            provider_metrics['total_claims'] / provider_metrics['unique_patients']
        )

        # Identify outliers and top performers
        analysis_results = {
            'total_providers': len(provider_metrics),
            'top_revenue_providers': self._get_top_providers(provider_metrics, 'total_revenue', 10),
            'high_efficiency_providers': self._get_top_providers(provider_metrics, 'revenue_per_patient', 10),
            'high_risk_providers': provider_metrics[
                provider_metrics['avg_patient_risk'] > provider_metrics['avg_patient_risk'].quantile(0.9)
            ].index.tolist(),
            'low_payment_rate_providers': provider_metrics[
                provider_metrics['payment_rate'] < 0.8
            ].index.tolist()
        }

        logger.info("Provider analysis completed", total_providers=analysis_results['total_providers'])
        return analysis_results

    def _get_top_providers(self, provider_metrics: pd.DataFrame, metric: str, top_n: int) -> List[str]:
        """Get top N providers by specified metric."""
        return provider_metrics.nlargest(top_n, metric).index.tolist()

    @delayed
    def process_diagnosis_trends(self, claims_partition: pd.DataFrame) -> pd.DataFrame:
        """Process diagnosis trends for a partition (delayed function)."""
        # Group by diagnosis code and calculate monthly trends
        monthly_trends = claims_partition.groupby(['diagnosis_code', 'service_year', 'service_month']).agg({
            'claim_id': 'count',
            'claim_amount': 'sum',
            'patient_id': 'nunique'
        }).reset_index()

        monthly_trends.columns = [
            'diagnosis_code', 'year', 'month', 'claim_count', 'total_amount', 'patient_count'
        ]

        return monthly_trends

    def run_comprehensive_analysis(self, input_path: str) -> Dict[str, Any]:
        """Run comprehensive analysis pipeline with distributed processing."""
        logger.info("Starting comprehensive distributed analysis")

        if not self.client:
            self.connect_to_cluster()

        try:
            # Load data
            claims_df = dd.read_csv(
                input_path,
                parse_dates=['service_date'],
                blocksize="64MB"
            )

            # Prepare data
            claims_df = self._apply_distributed_transformations(claims_df)

            # Run parallel analyses
            cohort_analysis_future = self.client.submit(
                self.process_patient_cohort_analysis, claims_df
            )
            provider_analysis_future = self.client.submit(
                self.parallel_provider_analysis, claims_df
            )

            # Process diagnosis trends using delayed functions
            partitions = claims_df.to_delayed()
            trend_futures = [self.process_diagnosis_trends(partition) for partition in partitions]
            diagnosis_trends = dd.from_delayed(trend_futures).compute()

            # Collect results
            results = {
                'cohort_analysis': cohort_analysis_future.result(),
                'provider_analysis': provider_analysis_future.result(),
                'diagnosis_trends': diagnosis_trends.to_dict('records'),
                'data_summary': {
                    'total_records': len(claims_df),
                    'date_range': {
                        'start': claims_df['service_date'].min().compute(),
                        'end': claims_df['service_date'].max().compute()
                    },
                    'unique_patients': claims_df['patient_id'].nunique().compute(),
                    'unique_providers': claims_df['provider_id'].nunique().compute()
                }
            }

            logger.info("Comprehensive analysis completed")
            return results

        except Exception as e:
            logger.error("Comprehensive analysis failed", error=str(e))
            raise
        finally:
            if self.cluster_address is None:  # Only close if we started local cluster
                self.close_cluster()

    def optimize_data_partitioning(self, df: dd.DataFrame, partition_column: str = 'service_year') -> dd.DataFrame:
        """Optimize data partitioning for better performance."""
        logger.info("Optimizing data partitioning", partition_column=partition_column)

        # Repartition based on the specified column for better locality
        optimized_df = df.set_index(partition_column, sorted=True)

        # Persist in memory if cluster has sufficient resources
        if self.client and self.client.cluster.total_memory > df.memory_usage(deep=True).sum() * 2:
            optimized_df = optimized_df.persist()
            logger.info("Data persisted in cluster memory")

        return optimized_df

    def monitor_processing_progress(self, futures: List[Any]) -> None:
        """Monitor progress of distributed processing tasks."""
        completed_count = 0
        total_tasks = len(futures)

        for future in as_completed(futures):
            completed_count += 1
            progress = (completed_count / total_tasks) * 100
            logger.info("Processing progress",
                       completed=completed_count,
                       total=total_tasks,
                       progress_percent=f"{progress:.1f}%")

            try:
                result = future.result()
                logger.debug("Task completed successfully", result_size=len(str(result)))
            except Exception as e:
                logger.error("Task failed", error=str(e))

        logger.info("All processing tasks completed")