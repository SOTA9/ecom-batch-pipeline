{{
    config(
        materialized='incremental',
        unique_key=['order_date', 'category_id', 'country_code'],
        incremental_strategy='merge',
        partition_by={'field': 'order_date', 'data_type': 'date'},
        cluster_by=['category_id', 'country_code']
    )
}}

WITH orders AS (
    SELECT * FROM {{ ref('fct_orders') }}
    {% if is_incremental() %}
    WHERE order_date >= DATE_SUB(CURRENT_DATE(), INTERVAL {{ var('late_arrival_lookback_days') }} DAY)
    {% endif %}
),

items AS (
    SELECT * FROM {{ ref('fct_order_items') }}
)

SELECT
    o.order_date,
    dpc.category_id,
    dpc.category_name,
    dpc.parent_category,
    dg.country_code,

    COUNT(DISTINCT o.order_id) AS order_count,
    COUNT(DISTINCT o.customer_key) AS unique_customers,
    SUM(o.total_amount_usd) AS gross_revenue_usd,
    SUM(CASE WHEN o.status = 'CANCELLED' THEN o.total_amount_usd ELSE 0 END) AS cancelled_revenue_usd,
    SUM(o.total_amount_usd)
        - SUM(CASE WHEN o.status = 'CANCELLED' THEN o.total_amount_usd ELSE 0 END) AS net_revenue_usd,
    AVG(o.total_amount_usd) AS avg_order_value_usd,
    CURRENT_TIMESTAMP() AS _refreshed_at
FROM orders o
LEFT JOIN items i ON o.order_key = i.order_key
LEFT JOIN {{ ref('dim_product') }} dp ON i.product_key = dp.product_key AND dp.is_current = TRUE
LEFT JOIN {{ ref('dim_product_category') }} dpc ON dp.category_id = dpc.source_category_id AND dpc.is_current = TRUE
LEFT JOIN {{ ref('dim_geography') }} dg ON o.geography_key = dg.geography_key
GROUP BY 1, 2, 3, 4, 5
