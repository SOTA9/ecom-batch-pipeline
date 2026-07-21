"""
Runs the dbt staging (Silver) models and their tests, triggered after
Bronze completes (regardless of partial Bronze failures failure
isolation). Runs on the same 30-min cadence as Bronze.
"""
from __future__ import annotations

from datetime import datetime, timedelta

from airflow import DAG
from airflow.operators.bash import BashOperator
from airflow.sensors.external_task import ExternalTaskSensor

from orchestration.dags.common import DEFAULT_ARGS, dbt_command, dbt_test_command, on_failure_slack_alert

with DAG(
    dag_id="ecom_silver_transform",
    description="dbt run + test: Bronze -> Silver (staging) models",
    schedule_interval="*/30 * * * *",
    start_date=datetime(2025, 1, 1),
    catchup=False,
    default_args=DEFAULT_ARGS,
    on_failure_callback=on_failure_slack_alert,
    max_active_runs=1,
    tags=["silver", "batch", "ecommerce", "dbt"],
) as dag:

    wait_for_bronze = ExternalTaskSensor(
        task_id="wait_for_bronze",
        external_dag_id="ecom_bronze_ingestion",
        external_task_id="bronze_complete",
        allowed_states=["success"],
        failed_states=["failed", "upstream_failed"],
        timeout=timedelta(minutes=40).total_seconds(),
        poke_interval=60,
        mode="reschedule",   # frees the worker slot while polling — cost/efficiency win
    )

    dbt_run_staging = BashOperator(
        task_id="dbt_run_staging",
        bash_command=dbt_command(select="staging.*"),
    )

    dbt_test_staging = BashOperator(
        task_id="dbt_test_staging",
        bash_command=dbt_test_command(select="staging.*"),
    )

    wait_for_bronze >> dbt_run_staging >> dbt_test_staging
