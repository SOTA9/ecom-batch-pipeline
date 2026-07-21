"""
Weekly housekeeping DAG — NOT part of the daily data path. Moves Bronze GCS
objects older than the retention window to Coldline storage, keeping the
hot Standard bucket small and cheap. Kept separate from the daily DAGs so a
slow archival job can never delay the data SLA.
"""
from __future__ import annotations

from datetime import datetime

import yaml
from airflow import DAG
from airflow.operators.python import PythonOperator

from orchestration.dags.common import DEFAULT_ARGS, on_failure_slack_alert

TABLES_YML = "/home/airflow/gcs/dags/ingestion/config/tables.yml"


def _archive_table(table_name: str, gcs_path_prefix: str, **_):
    from ingestion.extractors.gcs_loader import GCSBronzeLoader

    loader = GCSBronzeLoader()
    loader.archive_old_bronze_files(gcs_path_prefix, retention_days=90)


def _load_tables() -> dict:
    with open(TABLES_YML) as f:
        return yaml.safe_load(f)["tables"]


with DAG(
    dag_id="ecom_maintenance",
    description="Weekly: archive Bronze GCS files older than 90d to Coldline (cost control)",
    schedule_interval="0 4 * * 0",   # Sundays at 04:00 UTC
    start_date=datetime(2025, 1, 1),
    catchup=False,
    default_args=DEFAULT_ARGS,
    on_failure_callback=on_failure_slack_alert,
    max_active_runs=1,
    tags=["maintenance", "cost-optimization"],
) as dag:

    for table_name, cfg in _load_tables().items():
        PythonOperator(
            task_id=f"archive_{table_name}",
            python_callable=_archive_table,
            op_kwargs={"table_name": table_name, "gcs_path_prefix": cfg["gcs_path_prefix"]},
        )
