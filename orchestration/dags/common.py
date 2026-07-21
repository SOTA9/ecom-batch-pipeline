"""
Shared building blocks imported by every DAG in this project keeps
default_args, alerting, and dbt invocation consistent and DRY across the
Bronze/Silver/Snapshot/Gold DAGs.
"""
from __future__ import annotations

import os
from datetime import timedelta

from airflow.providers.slack.notifications.slack import send_slack_notification

PIPELINE_ENV = os.environ.get("PIPELINE_ENV", "dev")
GCP_PROJECT = os.environ.get("GCP_PROJECT")
SLACK_CONN_ID = "slack_data_alerts"
SLACK_CHANNEL = "#data-eng-alerts"

DEFAULT_ARGS = {
    "owner": "data-engineering",
    "retries": 2,
    "retry_delay": timedelta(minutes=5),
    "retry_exponential_backoff": True,
    "max_retry_delay": timedelta(minutes=30),
    "execution_timeout": timedelta(hours=2),
    "email_on_failure": False,   # Slack is primary channel; email optional add-on
    "depends_on_past": False,    # backfills for independent days must not serialize
}


def on_failure_slack_alert(context):
    """
    Airflow on_failure_callback -> posts a rich failure card to Slack,
    including task, DAG, execution date, and log link for fast triage.
    """
    ti = context["task_instance"]
    dag_id = context["dag"].dag_id
    exec_date = context["execution_date"]
    log_url = ti.log_url
    message = (
        f":red_circle: *Pipeline Failure*\n"
        f"*DAG:* `{dag_id}`  *Task:* `{ti.task_id}`\n"
        f"*Env:* `{PIPELINE_ENV}`  *Execution date:* `{exec_date}`\n"
        f"*Logs:* {log_url}"
    )
    notifier = send_slack_notification(
        slack_conn_id=SLACK_CONN_ID, text=message, channel=SLACK_CHANNEL
    )
    return notifier(context)


def dbt_command(select: str, target: str = PIPELINE_ENV, extra: str = "") -> str:
    """
    Builds a standardized dbt CLI invocation used by BashOperator tasks.
    `--fail-fast` stops the run at the first failing model  cheaper than
    letting a broken DAG burn further BigQuery bytes on a bad run.
    """
    return (
        f"cd /home/airflow/gcs/dags/dbt && "
        f"dbt run --select {select} --target {target} "
        f"--profiles-dir . --fail-fast {extra}"
    )


def dbt_test_command(select: str, target: str = PIPELINE_ENV) -> str:
    return (
        f"cd /home/airflow/gcs/dags/dbt && "
        f"dbt test --select {select} --target {target} --profiles-dir ."
    )
