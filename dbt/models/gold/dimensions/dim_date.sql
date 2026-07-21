-- SCD Type 0: static, built once, never modified. materialized as table.
{{ config(materialized='table', cluster_by=['date_day']) }}

WITH date_spine AS (
    SELECT DATE_ADD(DATE '2020-01-01', INTERVAL n DAY) AS date_day
    FROM UNNEST(GENERATE_ARRAY(0, 3650)) AS n
)

SELECT
    CAST(FORMAT_DATE('%Y%m%d', date_day) AS INT64) AS date_key,
    date_day,
    EXTRACT(YEAR FROM date_day) AS year,
    EXTRACT(MONTH FROM date_day) AS month,
    EXTRACT(DAY FROM date_day) AS day,
    EXTRACT(QUARTER FROM date_day) AS quarter,
    EXTRACT(DAYOFWEEK FROM date_day) AS day_of_week,
    FORMAT_DATE('%B', date_day) AS month_name,
    FORMAT_DATE('%A', date_day) AS day_name,
    CASE WHEN EXTRACT(DAYOFWEEK FROM date_day) IN (1, 7) THEN TRUE ELSE FALSE END AS is_weekend,
    CASE
        WHEN EXTRACT(MONTH FROM date_day) >= 2 THEN EXTRACT(YEAR FROM date_day)
        ELSE EXTRACT(YEAR FROM date_day) - 1
    END AS fiscal_year
FROM date_spine
