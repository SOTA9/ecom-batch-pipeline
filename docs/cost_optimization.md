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

## Decision checklist before adding a new heavy query/model

1. Does it filter on the partition column? If not, add one or reconsider
   the query.
2. Does it join on the clustered column? If not, clustering isn't helping.
3. Can it be incremental instead of a full rebuild?
4. Is there already a mart that answers this at lower cost?
5. Would this run daily/hourly forever, or is it a one-off — one-offs
   should use `--dry-run` first (`bq query --dry_run`) to estimate bytes
   before executing.
