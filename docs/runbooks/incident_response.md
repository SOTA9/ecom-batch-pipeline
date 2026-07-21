# Runbook — Incident Response

## Alert: Bronze extraction task failed (Slack `ecom_bronze_ingestion`)

1. Open the log link in the Slack alert.
2. Common causes:
   - Source DB connection timeout → check read-replica health/load.
   - Schema drift (new required column) → Bronze load uses
     `ALLOW_FIELD_ADDITION`; a *removed* column on a NOT NULL field will
     fail the load — check the source DDL change log.
   - Secret Manager access denied → check the pipeline service account's
     `roles/secretmanager.secretAccessor` binding.
3. The watermark was NOT advanced (see `docs/architecture.md` §3) — simply
   re-triggering the task after fixing the root cause is safe and will
   re-extract the same window with no gaps or duplicates downstream.

## Alert: Silver/Gold dbt run failed

1. Check whether it's a `dbt run` (transformation bug) or `dbt test`
   (data quality) failure — the Slack message includes the failing task.
2. For a `dbt test` failure: query the failing test's compiled SQL
   (`target/compiled/.../<test_name>.sql`) directly to see the offending
   rows before deciding whether to fix upstream data or adjust the test
   threshold.
3. Because Silver/Gold `merge` on a stable `unique_key`, re-running the
   model after a fix converges correctly without manual cleanup.

## Alert: DQ reconciliation failed (`ecom_gold_build` → `dq_reconciliation_and_logging`)

1. Query `analytics_ecommerce.data_quality_log` for the failing check's
   `details` column — it includes the raw metric values (e.g.
   `silver=X, gold=Y` for revenue reconciliation).
2. Orphan FK % spike → usually a Silver dimension source not landing in
   time; check `ecom_silver_transform` ran successfully for that table
   before Gold built.
3. Revenue/row-count mismatch → check for a partial `dbt run` (some models
   built, others didn't) — re-run the full `gold.* marts.*` selector.
4. Do NOT silence a failing check by raising its threshold without
   investigating root cause first — thresholds in
   `monitoring/reconciliation.py` are deliberately tight.

## Escalation
If a fix requires resetting a watermark or forcing a `--full-refresh`,
follow `docs/runbooks/backfill.md` rather than improvising — it documents
the safe, idempotent procedure.
