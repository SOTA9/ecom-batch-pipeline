-- Grain: one row per order_id + product_id (line item).
{{
    config(
        materialized='incremental',
        unique_key='order_item_key',
        incremental_strategy='merge',
        partition_by={'field': '_ingested_date', 'data_type': 'date'},
        cluster_by=['product_key', 'order_key']
    )
}}

WITH items AS (
    SELECT * FROM {{ ref('stg_order_items') }}
    {% if is_incremental() %}
    WHERE _ingested_date >= DATE_SUB(CURRENT_DATE(), INTERVAL {{ var('late_arrival_lookback_days') }} DAY)
    {% endif %}
)

SELECT
    {{ surrogate_key("cast(i.order_item_id as string)") }} AS order_item_key,
    {{ surrogate_key("cast(i.order_id as string)") }} AS order_key,
    COALESCE(dp.product_key, -1) AS product_key,

    i.order_item_id,
    i.order_id,
    i.product_id,
    i.quantity,
    i.unit_price_usd,
    i.line_total_usd,
    i._ingested_date
FROM items i
LEFT JOIN {{ ref('dim_product') }} dp
    ON i.product_id = dp.source_product_id AND dp.is_current = TRUE
