"""
Extracts every table declared in ingestion/config/tables.yml from source to
GCS to Bronze BigQuery, in parallel, on a fixed schedule.

"""
from __future__ import annotations

from datetime import datetime

import yaml
from airflow import DAG
from airflow.operators.bash import BashOperator
from airflow.operators.empty import EmptyOperator
from airflow.operators.python import PythonOperator
from airflow.utils.trigger_rule import TriggerRule

from orchestration.dags.common import DEFAULT_ARGS, on_failure_slack_alert

TABLES_YML = "/home/airflow/gcs/dags/ingestion/config/tables.yml"


def _load_table_names() -> list[str]:
    with open(TABLES_YML) as f:
        cfg = yaml.safe_load(f)
    return list(cfg["tables"].keys())


def _run_extraction(table_name: str, **_):
    # Deferred import keeps DAG-parse time fast (Airflow re-parses DAG files
    # frequently; heavy imports here would slow the whole scheduler).
    from ingestion.run_extraction import run_table_extraction

    return run_table_extraction(table_name)


with DAG(
    dag_id="ecom_bronze_ingestion",
    description="Batch extraction: source DB -> GCS Parquet -> Bronze BigQuery (idempotent, watermark-driven)",
    schedule_interval="*/30 * * * *",
    start_date=datetime(2025, 1, 1),
    catchup=False,
    default_args=DEFAULT_ARGS,
    on_failure_callback=on_failure_slack_alert,
    max_active_runs=1,          # avoid overlapping runs racing the same watermark rows
    tags=["bronze", "batch", "ecommerce"],
) as dag:

    start = EmptyOperator(task_id="start")

    extraction_tasks = []
    for table in _load_table_names():
        extract_task = PythonOperator(
            task_id=f"extract_{table}",
            python_callable=_run_extraction,
            op_kwargs={"table_name": table},
            sla=None,  # per-table SLA is enforced via tables.yml sla_minutes + a separate SLA sensor
        )
        extraction_tasks.append(extract_task)

    # Runs regardless of individual table success/failure -> Silver DAG's
    # ExternalTaskSensor can fire even on a partial-success Bronze run,
    # preserving failure isolation between Bronze and Silver layers.
    bronze_complete = EmptyOperator(
        task_id="bronze_complete", trigger_rule=TriggerRule.ALL_DONE
    )

    start >> extraction_tasks >> bronze_complete
