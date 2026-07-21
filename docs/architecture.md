# Architecture — Batch Medallion Pipeline

## 1. Scope

This is the **batch-only** slice of a Medallion Architecture analytics platform:
PostgreSQL/OLTP-style sources → GCS (Parquet) → BigQuery Bronze → dbt Silver →
dbt Gold (star schema) → dbt Marts. No streaming/Pub/Sub/Dataflow components —
those are out of scope by design so this template stays a clean, replicable
batch pattern.

## 2. Layer contracts

| Layer | Dataset | Contract | Materialization |
|---|---|---|---|
| Bronze | `raw_ecommerce` | Exact copy of source + pipeline metadata columns. Append-only. Never UPDATE/DELETE. | Native BQ tables, partitioned by `_ingested_date`, clustered by PK |
| Silver | `staging_ecommerce` | Deduplicated, typed, NULL-handled, one row per business key. | dbt incremental models, `merge` strategy |
| Snapshots | `snapshots_ecommerce` | SCD Type 2 history for genuinely slow-changing attributes only. | dbt snapshots (`check` strategy) |
| Gold | `analytics_ecommerce` | Star schema: dimensions + facts, surrogate keys, `-1` Unknown members. | dbt tables (dims), incremental merge (facts) |
| Marts | `marts_ecommerce` | Pre-aggregated, denormalized, BI-ready. | dbt incremental models |

## 3. Idempotency : how every layer can be safely re-run

- **Bronze**: watermark only advances *after* a successful GCS write + BQ
  load (see `ingestion/run_extraction.py`). A failed run leaves the
  watermark untouched — the next run re-extracts the same window. Bronze
  itself tolerates duplicate landed rows because it's append-only by design.
- **Silver**: `ROW_NUMBER() OVER (PARTITION BY natural_key ORDER BY
  updated_at DESC, _ingested_at DESC)` — re-running always converges on the
  same deduplicated result regardless of how many times Bronze re-landed a
  row. `incremental_strategy='merge'` on a stable `unique_key` means
  re-running a day's build overwrites, never duplicates.
- **Gold facts**: same merge-on-surrogate-key pattern.
- **Gold dimensions (SCD2)**: rebuilt fully from the snapshot table each run
  — deterministic and idempotent because the snapshot itself is the
  append-only source of truth for history.
- **Watermark control table**: `MERGE` (not `INSERT`) keyed on
  `table_name` — a retried extraction task overwrites its own control row.

## 4. SCD strategy decision framework

Apply this to every dimension before writing a snapshot:

1. Does the attribute ever change?  No: Type 0 (static) or Type 1 (overwrite).
2. Does the business need the historical value for reporting (e.g. "what
   tier was this customer when they ordered")?  No: Type 1 is sufficient.
3. How often does it change? Rarely (monthly/quarterly)  Type 2 snapshot is
   cheap. Very often (hourly/daily, e.g. `last_login`)  do NOT snapshot;
   that belongs in a fact table or Type 4 history table, not a dimension.
4. Table size : dbt snapshot cost scales with *change volume*, not table
   size (see §5), so even 100M+ row dimensions are fine to snapshot if the
   daily change rate is low.

This project's decisions: `dim_customer` (tier/segment) and `dim_product`
(price/category) and `dim_product_category` (hierarchy) are Type 2.
`dim_geography` and `dim_payment_method` are Type 1/static — no history has
analytical value there.

## 5. Why dbt snapshot ≠ full table copy (storage math)

A dbt snapshot with `strategy='check'` only inserts a new row for entities
whose tracked columns actually changed since the last run. For 1M
customers with a 2%/month change rate:

| Approach | Rows written/year | Storage/year |
|---|---|---|
| Full daily copy (anti-pattern) | 1M × 365 | ~73 GB — 99% redundant |
| dbt snapshot (this project) | 20,000/month × 12 | ~48 MB |
| Type 1 (no history) | 1M (once) | ~200 MB total |

## 6. Partitioning & clustering — cost and query performance

Every table of non-trivial size in this project is:
- **Partitioned by date** (`_ingested_date` in Bronze, `order_date` in
  Silver/Gold facts, `valid_from` in SCD2 dimensions) — BigQuery only scans
  the partitions touched by a query's date filter, which is the single
  biggest lever on bytes-scanned cost.
- **Clustered by the highest-cardinality join/filter key** (`customer_id`,
  `product_id`, `order_id`) — clustering co-locates rows so equality/range
  filters and joins on that key skip irrelevant blocks.
- **`require_partition_filter = true`** on Bronze tables in prod — prevents
  an accidental `SELECT *` from scanning 90 days of history.

Rule of thumb applied throughout: partition by the column most queries
filter on (almost always a date), cluster by the column most queries join
or filter on next (almost always a natural/surrogate key).

## 7. Cost optimization summary

See `docs/cost_optimization.md` for the full breakdown. Highlights:
- Parquet + Snappy on GCS (~5-10x smaller than CSV/JSON).
- BigQuery partition expiration on Bronze (90 days hot, then GCS Coldline/
  Archive lifecycle rules take over — data isn't lost, just cheaper).
- `maximum_bytes_billed` safety caps in the dbt profile per environment.
- dbt `--fail-fast` stops a broken run before it burns further query cost.
- Composer sized SMALL with autoscaling workers (1-3), not a fixed large
  environment running idle most of the day.
- `priority: batch` in the prod dbt BigQuery profile — non-urgent queries
  queue instead of consuming interactive slot capacity.

## 8. Monitoring & alerting

- Every DAG has a Slack `on_failure_callback` with a direct log link
  (`orchestration/dags/common.py`).
- `ecom_gold_build` ends with `monitoring/reconciliation.py`, which checks
  orphaned FK %, Gold-vs-Silver revenue reconciliation, and Bronze-vs-Silver
  row count reconciliation, logging every result to
  `analytics_ecommerce.data_quality_log` — the single source of truth for
  "is today's data trustworthy."
- `dbt source freshness` (see `_sources.yml`) catches upstream extraction
  delays before they become a Silver/Gold data gap.
- Composer `ExternalTaskSensor` chains (Bronze → Silver → Snapshots → Gold)
  give failure isolation: a Bronze table failing doesn't block Silver from
  processing tables that did land, and doesn't block yesterday's Gold data
  from continuing to be queryable.

## 9. Scalability notes

- `PostgresExtractor` uses server-side cursor pagination (`chunksize`) -
  extractor memory stays flat whether the table has 10K or 1B rows.
- Silver/Gold incremental models only rescan a bounded lookback window
  (`late_arrival_lookback_days`, default 3), not full table history, so
  build time and cost stay flat as tables grow — only the daily delta
  volume matters.
- Composer workers autoscale 1-3 to absorb backfill days without
  provisioning peak capacity year-round.
