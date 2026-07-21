{{
    config(
        materialized='incremental',
        unique_key=['order_date', 'country_code', 'region'],
        incremental_strategy='merge',
        partition_by={'field': 'order_date', 'data_type': 'date'},
        cluster_by=['country_code', 'region']
    )
}}

WITH orders AS (
    SELECT * FROM {{ ref('fct_orders') }}
    {% if is_incremental() %}
    WHERE order_date >= DATE_SUB(CURRENT_DATE(), INTERVAL {{ var('late_arrival_lookback_days') }} DAY)
    {% endif %}
)

SELECT
    o.order_date,
    dg.country_code,
    dg.region,
    COUNT(DISTINCT o.order_id) AS order_count,
    COUNT(DISTINCT o.customer_key) AS unique_customers,
    SUM(o.total_amount_usd) AS gross_revenue_usd,
    SUM(CASE WHEN o.status = 'CANCELLED' THEN o.total_amount_usd ELSE 0 END) AS cancelled_revenue_usd,
    SAFE_DIVIDE(SUM(o.total_amount_usd), NULLIF(COUNT(DISTINCT o.order_id), 0)) AS avg_order_value_usd,
    CURRENT_TIMESTAMP() AS _refreshed_at
FROM orders o
LEFT JOIN {{ ref('dim_geography') }} dg ON o.geography_key = dg.geography_key
GROUP BY 1, 2, 3