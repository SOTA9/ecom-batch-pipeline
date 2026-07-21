# Replication Checklist : Apply This Template to Any New Batch Project

## Phase 1 : Source assessment
- [ ] Inventory all source tables and row counts
- [ ] Identify incremental watermark column per table (`updated_at`,
      `created_at`) — declare in `ingestion/config/tables.yml`
- [ ] Run orphan FK checks on the source system before building anything
- [ ] Identify soft-delete pattern (status column vs. `deleted_at`)
- [ ] Confirm timezone of all timestamp columns (normalize to UTC in Silver)
- [ ] Identify JSON/BLOB columns needing parsing
- [ ] Confirm extraction connects to a read replica, never the primary

## Phase 2 : Bronze setup
- [ ] `terraform apply` in `infrastructure/` to create buckets + datasets
- [ ] Add DDL for the new table to `ingestion/sql/bronze_ddl.sql`
      (partition by `_ingested_date`, cluster by PK)
- [ ] Add the table to `ingestion/config/tables.yml`
- [ ] Validate: re-running `ingestion/run_extraction.py --table X` twice in
      a row produces no watermark advancement error and no data loss

## Phase 3 : Silver / staging
- [ ] Copy `dbt/models/staging/stg_orders.sql` as a template for the new
      table; adjust column casts/cleaning rules
- [ ] Add dedup `ROW_NUMBER()` on the natural key
- [ ] Add the source to `dbt/models/staging/_sources.yml` with a freshness
      SLA
- [ ] Add tests to `dbt/models/staging/schema.yml`
      (`unique`, `not_null`, `accepted_values`, `relationships`)

## Phase 4 — Snapshots & Gold dimensions
- [ ] Run the SCD decision framework (`docs/architecture.md` §4) on every
      new dimension
- [ ] For Type 2 dimensions only: add a `dbt/snapshots/snap_<entity>.sql`
      with a deliberately narrow `check_cols` list (exclude noisy columns)
- [ ] Build `dbt/models/gold/dimensions/dim_<entity>.sql` reading from the
      snapshot, with a surrogate key via the `surrogate_key()` macro
- [ ] Add the `-1` Unknown member row via `UNION ALL`
- [ ] For Type 1/static dimensions: simple `table` materialization, no
      snapshot

## Phase 5 — Gold facts
- [ ] Define the grain explicitly (one row per what?)
- [ ] `LEFT JOIN` to every dimension — never `INNER JOIN` (never silently
      drop fact rows on an unresolved FK)
- [ ] `COALESCE(dim_key, -1)` on every dimension FK
- [ ] Partition by the fact's primary date column, cluster by the most
      commonly filtered/joined FK
- [ ] Add reconciliation checks to `monitoring/reconciliation.py`
      (row count + revenue/measure sum vs. Silver source)

## Phase 6 — Orchestration
- [ ] New source tables need no DAG change (Bronze DAG reads
      `tables.yml` dynamically) — confirm the new task appears
- [ ] Add new dbt selectors to the Silver/Gold DAG `dbt run --select`
      calls if models were added outside existing tags/folders
- [ ] Confirm `ExternalTaskSensor` chain still holds:
      Bronze → Silver → Snapshots → Gold
- [ ] Test a 7-day backfill in a dev/staging environment before prod cutover

## Phase 7 — Monitoring & final validation
- [ ] Row count reconciliation: Silver == Bronze distinct-key count
      (post-dedup)
- [ ] Revenue/measure reconciliation: Gold fact sum == Silver source sum
- [ ] Dimension coverage: 0 orphaned FKs in facts (or documented exception
      threshold in `monitoring/reconciliation.py`)
- [ ] BI smoke test: primary dashboard query returns in < 3 seconds
      (validates mart pre-aggregation and clustering choices)
- [ ] Full 7-day backfill test in prod-like environment: no failures, no
      data gaps, Slack alerting fires correctly on an injected failure
