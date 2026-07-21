"""
End-to-end data quality reconciliation, run as the last task of
ecom_gold_build. Encodes the "Final Validation Before Going Live" checklist
from the architecture doc as executable, repeatable checks, and persists
every result to analytics_ecommerce.data_quality_log for trend monitoring
and alerting (see monitoring/dashboards/monitoring_queries.sql).

Each check returns a dict: {check_name, table_name, passed, total_rows,
metric_value, threshold, details} — uniform shape for logging + Slack alerts.
"""
from __future__ import annotations

import logging
from datetime import datetime, timezone
from typing import List

from google.cloud import bigquery

from ingestion.config.settings import get_settings

logger = logging.getLogger(__name__)

# Thresholds are intentionally centralized here (not scattered across dbt
# tests) so they can be tuned without touching SQL models.
ORPHAN_FK_PCT_THRESHOLD = 0.5          # fail if >0.5% of fct_orders rows have an unresolved FK
REVENUE_RECONCILIATION_PCT_THRESHOLD = 0.1   # Gold vs Silver revenue must match within 0.1%
ROW_COUNT_RECONCILIATION_PCT_THRESHOLD = 0.1  # Silver vs Bronze (post-dedup) row count tolerance
LTV_REVENUE_RECONCILIATION_PCT_THRESHOLD = 0.1  # mart_customer_ltv total vs fct_orders total


def _client() -> bigquery.Client:
    settings = get_settings()
    return bigquery.Client(project=settings.gcp_project)


def _scalar(client: bigquery.Client, query: str) -> float:
    result = list(client.query(query).result())
    return float(result[0][0]) if result and result[0][0] is not None else 0.0


def check_orphaned_customer_fk() -> dict:
    client = _client()
    query = """
        SELECT
            COUNT(*) AS total_rows,
            COUNTIF(customer_key = -1) AS orphaned,
            SAFE_DIVIDE(COUNTIF(customer_key = -1), COUNT(*)) * 100 AS orphan_pct
        FROM `{project}.analytics_ecommerce.fct_orders`
        WHERE order_date = CURRENT_DATE() - 1
    """.format(project=get_settings().gcp_project)
    row = list(client.query(query).result())[0]
    orphan_pct = row.orphan_pct or 0.0
    passed = orphan_pct <= ORPHAN_FK_PCT_THRESHOLD
    return {
        "check_name": "orphaned_customer_fk_pct",
        "table_name": "fct_orders",
        "passed": passed,
        "total_rows": row.total_rows,
        "metric_value": orphan_pct,
        "threshold": ORPHAN_FK_PCT_THRESHOLD,
        "details": f"{row.orphaned} of {row.total_rows} rows orphaned yesterday",
    }


def check_revenue_reconciliation() -> dict:
    """Gold fct_orders total revenue must match Silver stg_orders total revenue."""
    client = _client()
    project = get_settings().gcp_project
    silver_total = _scalar(
        client,
        f"""SELECT SUM(total_amount_usd) FROM `{project}.staging_ecommerce.stg_orders`
            WHERE order_date = CURRENT_DATE() - 1""",
    )
    gold_total = _scalar(
        client,
        f"""SELECT SUM(total_amount_usd) FROM `{project}.analytics_ecommerce.fct_orders`
            WHERE order_date = CURRENT_DATE() - 1""",
    )
    diff_pct = abs(silver_total - gold_total) / silver_total * 100 if silver_total else 0.0
    passed = diff_pct <= REVENUE_RECONCILIATION_PCT_THRESHOLD
    return {
        "check_name": "revenue_reconciliation_pct_diff",
        "table_name": "fct_orders_vs_stg_orders",
        "passed": passed,
        "total_rows": None,
        "metric_value": diff_pct,
        "threshold": REVENUE_RECONCILIATION_PCT_THRESHOLD,
        "details": f"silver={silver_total}, gold={gold_total}",
    }


def check_row_count_reconciliation() -> dict:
    """Silver row count (post-dedup) should track Bronze distinct-key count closely."""
    client = _client()
    project = get_settings().gcp_project
    bronze_distinct = _scalar(
        client,
        f"""SELECT COUNT(DISTINCT id) FROM `{project}.raw_ecommerce.raw_postgres_orders`
            WHERE _ingested_date = CURRENT_DATE() - 1""",
    )
    silver_count = _scalar(
        client,
        f"""SELECT COUNT(*) FROM `{project}.staging_ecommerce.stg_orders`
            WHERE order_date = CURRENT_DATE() - 1""",
    )
    diff_pct = (
        abs(bronze_distinct - silver_count) / bronze_distinct * 100 if bronze_distinct else 0.0
    )
    passed = diff_pct <= ROW_COUNT_RECONCILIATION_PCT_THRESHOLD
    return {
        "check_name": "row_count_reconciliation_pct_diff",
        "table_name": "stg_orders_vs_raw_postgres_orders",
        "passed": passed,
        "total_rows": int(silver_count),
        "metric_value": diff_pct,
        "threshold": ROW_COUNT_RECONCILIATION_PCT_THRESHOLD,
        "details": f"bronze_distinct={bronze_distinct}, silver={silver_count}",
    }


def check_ltv_revenue_reconciliation() -> dict:
    """
    mart_customer_ltv.lifetime_revenue_usd summed across all customers should
    match fct_orders total revenue for the same filter (customer_key != -1,
    not cancelled) — both are built from the same source with the same
    filter logic, so any drift means one of the two builds is stale or the
    filter logic has silently diverged between the two models.
    """
    client = _client()
    project = get_settings().gcp_project
    ltv_total = _scalar(
        client,
        f"""SELECT SUM(lifetime_revenue_usd) FROM `{project}.marts_ecommerce.mart_customer_ltv`""",
    )
    fct_total = _scalar(
        client,
        f"""SELECT SUM(total_amount_usd) FROM `{project}.analytics_ecommerce.fct_orders`
            WHERE customer_key != -1 AND is_cancelled = FALSE""",
    )
    diff_pct = abs(ltv_total - fct_total) / fct_total * 100 if fct_total else 0.0
    passed = diff_pct <= LTV_REVENUE_RECONCILIATION_PCT_THRESHOLD
    return {
        "check_name": "ltv_revenue_reconciliation_pct_diff",
        "table_name": "mart_customer_ltv_vs_fct_orders",
        "passed": passed,
        "total_rows": None,
        "metric_value": diff_pct,
        "threshold": LTV_REVENUE_RECONCILIATION_PCT_THRESHOLD,
        "details": f"mart_customer_ltv={ltv_total}, fct_orders={fct_total}",
    }


def check_ltv_revenue_reconciliation() -> dict:
    """
    mart_customer_ltv.lifetime_revenue_usd summed across all customers should
    reconcile against fct_orders total revenue (same filters: non-cancelled,
    customer_key != -1). This is the mart's dashboard is now live (Customer
    LTV & RFM Segments), so per the traceability rule in
    docs/business_requirements.md its primary KPI needs a reconciliation
    check like every other dashboard-facing mart.
    """
    client = _client()
    project = get_settings().gcp_project
    ltv_total = _scalar(
        client,
        f"""SELECT SUM(lifetime_revenue_usd) FROM `{project}.marts_ecommerce.mart_customer_ltv`""",
    )
    orders_total = _scalar(
        client,
        f"""SELECT SUM(total_amount_usd) FROM `{project}.analytics_ecommerce.fct_orders`
            WHERE customer_key != -1 AND is_cancelled = FALSE""",
    )
    diff_pct = abs(ltv_total - orders_total) / orders_total * 100 if orders_total else 0.0
    passed = diff_pct <= LTV_REVENUE_RECONCILIATION_PCT_THRESHOLD
    return {
        "check_name": "ltv_revenue_reconciliation_pct_diff",
        "table_name": "mart_customer_ltv_vs_fct_orders",
        "passed": passed,
        "total_rows": None,
        "metric_value": diff_pct,
        "threshold": LTV_REVENUE_RECONCILIATION_PCT_THRESHOLD,
        "details": f"ltv_total={ltv_total}, fct_orders_total={orders_total}",
    }


def _log_results(results: List[dict]) -> None:
    client = _client()
    project = get_settings().gcp_project
    table = f"{project}.analytics_ecommerce.data_quality_log"
    now = datetime.now(timezone.utc).isoformat()
    rows = [
        {
            "check_run_at": now,
            "check_name": r["check_name"],
            "table_name": r["table_name"],
            "passed": r["passed"],
            "total_rows": r["total_rows"],
            "metric_value": r["metric_value"],
            "threshold": r["threshold"],
            "details": r["details"],
        }
        for r in results
    ]
    errors = client.insert_rows_json(table, rows)
    if errors:
        logger.error(f"Failed to log DQ results: {errors}")


def run_all_checks() -> List[dict]:
    results = [
        check_orphaned_customer_fk(),
        check_revenue_reconciliation(),
        check_row_count_reconciliation(),
        check_ltv_revenue_reconciliation(),
    ]
    _log_results(results)
    for r in results:
        level = logging.INFO if r["passed"] else logging.ERROR
        logger.log(level, f"DQ check {r['check_name']}: passed={r['passed']} details={r['details']}")
    return results

