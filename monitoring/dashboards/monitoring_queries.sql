-- Paste these into Looker Studio / any BI tool as custom SQL data sources
-- to build the pipeline health dashboard.

-- 1. Rolling 30-day pass/fail rate per check
SELECT
    check_name,
    table_name,
    DATE(check_run_at) AS check_date,
    passed,
    metric_value,
    threshold
FROM `{project}.analytics_ecommerce.data_quality_log`
WHERE check_run_at >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 30 DAY)
ORDER BY check_run_at DESC;

-- 2. Current failing checks (for an at-a-glance red/green tile)
SELECT check_name, table_name, metric_value, threshold, details, check_run_at
FROM `{project}.analytics_ecommerce.data_quality_log`
WHERE DATE(check_run_at) = CURRENT_DATE()
  AND passed = FALSE;

-- 3. BigQuery cost/bytes-scanned trend per dbt model (requires INFORMATION_SCHEMA access)
SELECT
    DATE(creation_time) AS run_date,
    job_id,
    query,
    total_bytes_processed / POW(10, 9) AS gb_scanned,
    total_bytes_billed / POW(10, 9) AS gb_billed,
    ROUND(total_bytes_billed / POW(10, 12) * 5, 4) AS estimated_cost_usd  -- on-demand $5/TB, adjust for your pricing
FROM `{project}.region-us.INFORMATION_SCHEMA.JOBS_BY_PROJECT`
WHERE creation_time >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 7 DAY)
  AND query LIKE '%analytics_ecommerce%'
ORDER BY total_bytes_billed DESC
LIMIT 100;

-- 4. Watermark freshness / staleness per source table (feeds an SLA tile)
SELECT
    table_name,
    last_watermark,
    last_run_at,
    status,
    TIMESTAMP_DIFF(CURRENT_TIMESTAMP(), last_run_at, MINUTE) AS minutes_since_last_run
FROM `{project}.raw_ecommerce.pipeline_watermarks`
ORDER BY last_run_at ASC;
