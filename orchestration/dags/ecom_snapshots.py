"""
Runs dbt snapshot for every SCD Type 2 source once daily. Snapshots must run
BEFORE the Gold DAG (dim_customer/dim_product/dim_product_category read from
these snapshot tables) enforced via ExternalTaskSensor in the Gold DAG,
not via a hardcoded time gap, per the "never hardcode time dependencies"
convention.

Cost note: dbt snapshot only inserts rows for entities that actually
changed since the last run, this is NOT a full-table copy,
so daily cadence is cheap even at large dimension sizes.
"""
from __future__ import annotations

from datetime import datetime, timedelta

from airflow import DAG
from airflow.operators.bash import BashOperator
from airflow.sensors.external_task import ExternalTaskSensor

from orchestration.dags.common import DEFAULT_ARGS, on_failure_slack_alert

SNAPSHOT_CMD = (
    "cd /home/airflow/gcs/dags/dbt && "
    "dbt snapshot --select {select} --target {target} --profiles-dir ."
)

with DAG(
    dag_id="ecom_snapshots",
    description="Daily dbt snapshot run for SCD Type 2 dimension sources",
    schedule_interval="0 2 * * *",   # 02:00 UTC daily
    start_date=datetime(2025, 1, 1),
    catchup=False,
    default_args=DEFAULT_ARGS,
    on_failure_callback=on_failure_slack_alert,
    max_active_runs=1,
    tags=["snapshots", "scd2", "batch", "ecommerce", "dbt"],
) as dag:

    wait_for_silver = ExternalTaskSensor(
        task_id="wait_for_silver",
        external_dag_id="ecom_silver_transform",
        external_task_id="dbt_test_staging",
        allowed_states=["success"],
        failed_states=["failed", "upstream_failed"],
        timeout=timedelta(hours=1).total_seconds(),
        poke_interval=60,
        mode="reschedule",
    )

    snapshot_customers = BashOperator(
        task_id="dbt_snapshot_customers",
        bash_command=SNAPSHOT_CMD.format(select="snap_customers", target="{{ var.value.pipeline_env }}"),
    )
    snapshot_products = BashOperator(
        task_id="dbt_snapshot_products",
        bash_command=SNAPSHOT_CMD.format(select="snap_products", target="{{ var.value.pipeline_env }}"),
    )
    snapshot_categories = BashOperator(
        task_id="dbt_snapshot_categories",
        bash_command=SNAPSHOT_CMD.format(select="snap_categories", target="{{ var.value.pipeline_env }}"),
    )

    wait_for_silver >> [snapshot_customers, snapshot_products, snapshot_categories]
