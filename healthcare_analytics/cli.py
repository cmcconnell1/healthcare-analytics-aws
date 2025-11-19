"""Command line interface for healthcare analytics pipeline."""

import typer
from typing import Optional
from rich.console import Console
from healthcare_analytics.core.pipeline_manager import PipelineManager
from healthcare_analytics.utils.logger import get_logger

app = typer.Typer(help="Healthcare Analytics Pipeline CLI")
console = Console()
logger = get_logger(__name__)


@app.command()
def run_pipeline(
    pipeline_name: str = typer.Argument(..., help="Name of the pipeline to run"),
    config_file: Optional[str] = typer.Option(None, "--config", "-c", help="Configuration file path"),
    dry_run: bool = typer.Option(False, "--dry-run", help="Run in dry-run mode"),
) -> None:
    """Run a healthcare data analytics pipeline."""
    try:
        manager = PipelineManager(config_file)

        if dry_run:
            console.print(f"[yellow]Dry run mode: Would execute pipeline '{pipeline_name}'[/yellow]")
            return

        console.print(f"[green]Starting pipeline: {pipeline_name}[/green]")
        result = manager.run_pipeline(pipeline_name)

        if result.success:
            console.print(f"[green]Pipeline completed successfully: {result.records_processed} records processed[/green]")
        else:
            console.print(f"[red]Pipeline failed: {result.error_message}[/red]")
            raise typer.Exit(1)

    except Exception as e:
        logger.error(f"Pipeline execution failed: {e}")
        console.print(f"[red]Error: {e}[/red]")
        raise typer.Exit(1)


@app.command()
def validate_data(
    dataset_path: str = typer.Argument(..., help="Path to dataset for validation"),
    expectation_suite: str = typer.Option("default", help="Great Expectations suite name"),
) -> None:
    """Validate healthcare data quality using Great Expectations."""
    from healthcare_analytics.core.data_validator import DataValidator

    try:
        validator = DataValidator()
        results = validator.validate_dataset(dataset_path, expectation_suite)

        if results.success:
            console.print(f"[green]Data validation passed: {results.evaluated_expectations} expectations met[/green]")
        else:
            console.print(f"[red]Data validation failed: {results.statistics['unsuccessful_expectations']} expectations failed[/red]")
            raise typer.Exit(1)

    except Exception as e:
        logger.error(f"Data validation failed: {e}")
        console.print(f"[red]Error: {e}[/red]")
        raise typer.Exit(1)


def main() -> None:
    """Main entry point."""
    app()


if __name__ == "__main__":
    main()