"""
estimate_query_cost.py
========================
Cost-control helper: dry-runs a SQL file against BigQuery and reports bytes
scanned + estimated cost, without executing or billing for the query.
Use before adding any new heavy model or ad hoc analysis query.

Usage:
    python scripts/estimate_query_cost.py path/to/query.sql
"""
from __future__ import annotations

import sys

from google.cloud import bigquery

ON_DEMAND_USD_PER_TB = 5.00  # adjust to your org's negotiated on-demand rate


def estimate(sql_path: str) -> None:
    with open(sql_path) as f:
        query = f.read()

    client = bigquery.Client()
    job_config = bigquery.QueryJobConfig(dry_run=True, use_query_cache=False)
    job = client.query(query, job_config=job_config)

    bytes_scanned = job.total_bytes_processed
    gb_scanned = bytes_scanned / (1024**3)
    tb_scanned = bytes_scanned / (1024**4)
    est_cost = tb_scanned * ON_DEMAND_USD_PER_TB

    print(f"Query: {sql_path}")
    print(f"Bytes scanned: {bytes_scanned:,}")
    print(f"GB scanned:    {gb_scanned:,.3f}")
    print(f"Estimated cost: ${est_cost:,.4f} (at ${ON_DEMAND_USD_PER_TB}/TB)")

    if gb_scanned > 100:
        print("\n⚠️  This query scans >100GB — confirm partition/cluster "
              "filters are present before running in prod.")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("Usage: python estimate_query_cost.py <path_to_sql_file>")
        sys.exit(1)
    estimate(sys.argv[1])
