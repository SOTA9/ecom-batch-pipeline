"""
Runs the full Gold layer build (dimensions -> facts -> marts) after
snapshots complete, then executes the data-quality reconciliation suite
and logs results to the monitoring DQ table. This is the DAG that failing
should actually page someone — it is the layer BI dashboards read from.
"""
from __future__ import annotations

from datetime import datetime, timedelta

from airflow import DAG
from airflow.operators.bash import BashOperator
from airflow.operators.python import PythonOperator
from airflow.sensors.external_task import ExternalTaskSensor

from orchestration.dags.common import DEFAULT_ARGS, dbt_command, dbt_test_command, on_failure_slack_alert


def _run_dq_reconciliation(**_):
    from monitoring.reconciliation import run_all_checks

    results = run_all_checks()
    failed = [r for r in results if not r["passed"]]
    if failed:
        raise ValueError(f"Data quality reconciliation failed: {failed}")
    return results


with DAG(
    dag_id="ecom_gold_build",
    description="dbt run: Gold dimensions -> facts -> marts, then DQ reconciliation + logging",
    schedule_interval="0 3 * * *",   # 03:00 UTC daily, after snapshots
    start_date=datetime(2025, 1, 1),
    catchup=False,
    default_args=DEFAULT_ARGS,
    on_failure_callback=on_failure_slack_alert,
    max_active_runs=1,
    tags=["gold", "batch", "ecommerce", "dbt"],
) as dag:

    wait_for_snapshots = ExternalTaskSensor(
        task_id="wait_for_snapshots",
        external_dag_id="ecom_snapshots",
        external_task_id="dbt_snapshot_categories",
        allowed_states=["success"],
        failed_states=["failed", "upstream_failed"],
        timeout=timedelta(hours=1).total_seconds(),
        poke_interval=60,
        mode="reschedule",
    )

    dbt_run_dimensions = BashOperator(
        task_id="dbt_run_dimensions",
        bash_command=dbt_command(select="gold.dimensions.*"),
    )

    dbt_run_facts = BashOperator(
        task_id="dbt_run_facts",
        bash_command=dbt_command(select="gold.facts.*"),
    )

    dbt_run_marts = BashOperator(
        task_id="dbt_run_marts",
        bash_command=dbt_command(select="marts.*"),
    )

    dbt_test_gold = BashOperator(
        task_id="dbt_test_gold",
        bash_command=dbt_test_command(select="gold.* marts.*"),
    )

    dq_reconciliation = PythonOperator(
        task_id="dq_reconciliation_and_logging",
        python_callable=_run_dq_reconciliation,
    )

    (
        wait_for_snapshots
        >> dbt_run_dimensions
        >> dbt_run_facts
        >> dbt_run_marts
        >> dbt_test_gold
        >> dq_reconciliation
    )
