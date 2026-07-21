# Runbook — Historical Backfill

## When to use
- Initial go-live load of a new source table
- Recovering from an extended outage (source or pipeline)
- Reprocessing after a bug fix in Silver/Gold logic

## Procedure

### 1. Bronze backfill (idempotent — safe to re-run)
```bash
# Reset the watermark to force a full historical re-extract for one table
# (only do this for a genuine backfill, not a routine re-run):
bq query --use_legacy_sql=false '
  UPDATE `PROJECT.raw_ecommerce.pipeline_watermarks`
  SET last_watermark = TIMESTAMP("2020-01-01"), status = "SUCCESS"
  WHERE table_name = "orders"
'

# Trigger the extraction task manually via Airflow CLI/UI, or:
PIPELINE_ENV=prod python -m ingestion.run_extraction --table orders
```
Because extraction is watermark-driven and idempotent (see
`docs/architecture.md` §3), this is always safe to re-run — worst case it
re-lands some already-loaded rows into append-only Bronze, which Silver's
dedup handles.

### 2. Silver / Gold backfill
```bash
# Full refresh for the affected models only — avoid --full-refresh on the
# entire project, which is expensive and usually unnecessary.
dbt run --select stg_orders --full-refresh --target prod
dbt run --select +fct_orders --target prod   # + rebuilds everything downstream too
dbt test --select stg_orders fct_orders --target prod
```

### 3. Backfill via Airflow (for a specific historical date range)
```bash
airflow dags backfill ecom_bronze_ingestion \
  --start-date 2025-01-01 --end-date 2025-01-07

airflow dags backfill ecom_silver_transform \
  --start-date 2025-01-01 --end-date 2025-01-07
```
DAGs are parameterized with `execution_date` and have
`depends_on_past=False`, so historical days can run in parallel without
serializing behind today's runs.

### 4. Post-backfill validation
Run the reconciliation checks manually before declaring the backfill done:
```bash
python -c "from monitoring.reconciliation import run_all_checks; print(run_all_checks())"
```
All three checks (orphan FK %, revenue reconciliation, row count
reconciliation) must pass before downstream BI dashboards are trusted.
