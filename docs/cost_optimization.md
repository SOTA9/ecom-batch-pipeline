# Cost Optimization Guide

## BigQuery : bytes scanned is the dominant cost driver

1. **Partition pruning**: every large table is partitioned by date. Always
   filter on the partition column in ad hoc queries
   (`WHERE order_date >= ...`), never rely on `LIMIT` to save cost `LIMIT`
   does not reduce bytes scanned in BigQuery.
2. **Clustering**: co-locates rows by the most common join/filter key
   (`customer_id`, `product_id`). Combined with partitioning, this can cut a
   full-table scan down to a few MB for a well-targeted query.
3. **`require_partition_filter = true`** on Bronze tables in prod , makes an
   accidental unfiltered query fail fast instead of scanning 90 days.
4. **`maximum_bytes_billed`** cap set per dbt target (500GB dev / 2TB prod)
    a runaway query fails instead of silently costing hundreds of dollars.
5. **`--fail-fast`** on every `dbt run`  stops at the first failing model
   instead of continuing to build (and bill for) downstream models on bad
   data.
6. **On-demand vs. slots**: this template assumes on-demand pricing
   ($/TB scanned). If daily scanned bytes exceed roughly 20-30 TB/day
   sustained, evaluate BigQuery editions/flat-rate slots instead — the
   crossover point is workload-specific; benchmark before switching.
7. **Materialization choice**: staging/gold facts are `incremental` +
   `merge` (only touch changed rows); Gold dimensions are full `table`
   rebuilds because dimension tables are small relative to facts — always
   default to incremental unless the table is provably small.

## GCS — storage class tiering

| Age | Storage class | ~Cost vs Standard |
|---|---|---|
| 0-90 days | Standard | 1x (baseline) |
| 90-365 days | Coldline | ~0.25x |
| 365+ days | Archive | ~0.06x |

Implemented via `google_storage_bucket.lifecycle_rule` in
`infrastructure/gcs.tf` — fully automatic, no operational overhead.
Parquet + Snappy compression additionally shrinks raw bytes ~5-10x vs
CSV/JSON before any tiering discount is even applied.

## Compute — Cloud Composer sizing

- Environment size `ENVIRONMENT_SIZE_SMALL` is sufficient for ~4 DAGs /
  ~20 tasks per day at typical enterprise batch volumes. Scale up only if
  scheduler heartbeat lag or task queueing becomes visible in Airflow's
  own metrics — don't pre-provision for a peak that may never come.
- Worker autoscaling (`min_count=1, max_count=3`) absorbs backfill days
  without paying for 3 workers idling the other 360 days a year.
- `mode="reschedule"` on every `ExternalTaskSensor` releases the worker
  slot while polling instead of holding it — meaningfully cheaper at scale
  than `mode="poke"`.

## Ingestion — extraction efficiency

- Server-side cursor pagination bounds extractor memory and avoids
  provisioning large Cloud Composer workers just to hold a giant DataFrame.
- Only `SELECT` needed columns where source schema is known and stable;
  avoid `SELECT *` on very wide OLTP tables if bandwidth/egress cost is a
  concern (egress from Cloud SQL to Composer is typically free within the
  same region — verify for your topology).

## Looker — BI-layer cost control

Looker fires a live BigQuery query per Explore/dashboard interaction unless
it's served from cache, so the same partition/clustering discipline used
elsewhere in this repo has to be mirrored in LookML, not just in dbt/BigQuery.

- **`datagroup` tied to the pipeline, not a clock**: `ecom_gold_default` in
  `models/ecommerce.model.lkml` uses `sql_trigger` against
  `data_quality_log.check_run_at` with `max_cache_age: "26 hours"` — Looker
  only re-queries BigQuery after the Gold DAG has actually landed new data,
  not on a fixed schedule that might run before or long after the real
  refresh.
- **Explores default to pre-aggregated Marts**: `mart_daily_revenue`,
  `mart_customer_ltv`, `mart_product_performance`, etc. read the dbt Gold
  Marts tables directly — no Looker PDTs/`aggregate_table` blocks are needed
  since that rollup already happened once in dbt rather than being
  recomputed per-viewer.
- **`always_filter` on raw fact explores**: `fct_orders` is the one explore
  backed by an unaggregated fact table. It carries
  `always_filter: { filters: [fct_orders.order_date: "90 days"] }` so an
  analyst poking around in Explore can't trigger a full-history scan by
  accident — this is the LookML-side mirror of `require_partition_filter =
  true` on Bronze in BigQuery.
- **Dashboard filter `listen` blocks must reference their own tile's
  explore.** A tile on `fct_orders` listening to a field that belongs to
  `mart_daily_revenue` silently fails to restrict that tile's query —
  the filter looks wired up in the dashboard but the underlying query runs
  unfiltered every load. Double-check every `listen:` maps to a field on
  the same `explore:` as its element when adding new tiles.

## Decision checklist before adding a new heavy query/model

1. Does it filter on the partition column? If not, add one or reconsider
   the query.
2. Does it join on the clustered column? If not, clustering isn't helping.
3. Can it be incremental instead of a full rebuild?
4. Is there already a mart that answers this at lower cost?
5. Would this run daily/hourly forever, or is it a one-off — one-offs
   should use `--dry-run` first (`bq query --dry_run`) to estimate bytes
   before executing.
