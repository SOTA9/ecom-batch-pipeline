{{
    config(
        materialized='incremental',
        unique_key='order_key',
        incremental_strategy='merge',
        partition_by={'field': 'order_date', 'data_type': 'date'},
        cluster_by=['customer_key', 'status']
    )
}}

WITH orders AS (
    SELECT * FROM {{ ref('stg_orders') }}
    {% if is_incremental() %}
    WHERE order_date >= DATE_SUB(CURRENT_DATE(), INTERVAL {{ var('late_arrival_lookback_days') }} DAY)
    {% endif %}
),

item_agg AS (
    SELECT
        order_id,
        COUNT(*) AS item_count,
        SUM(quantity) AS total_quantity
    FROM {{ ref('stg_order_items') }}
    GROUP BY order_id
)

SELECT
    {{ surrogate_key("cast(o.order_id as string)") }} AS order_key,
    COALESCE(dc.customer_key, -1) AS customer_key,
    COALESCE(dg.geography_key, -1) AS geography_key,
    dd.date_key AS order_date_key,
    COALESCE(dpm.payment_method_key, -1) AS payment_method_key,

    o.order_id,
    o.status,
    o.payment_method,
    o.discount_code,
    o.order_date,

    o.total_amount_usd,
    oi.item_count,
    oi.total_quantity,
    o.delivery_hours,
    o.is_cancelled,

    o.created_at_utc,
    o.updated_at_utc
FROM orders o
LEFT JOIN {{ ref('dim_customer') }} dc
    ON o.customer_id = dc.source_customer_id AND dc.is_current = TRUE
LEFT JOIN {{ ref('dim_geography') }} dg
    ON o.shipping_address_id = dg.source_address_id
LEFT JOIN {{ ref('dim_date') }} dd
    ON o.order_date = dd.date_day
LEFT JOIN {{ ref('dim_payment_method') }} dpm
    ON o.payment_method = dpm.payment_method
LEFT JOIN item_agg oi
    ON o.order_id = oi.order_id
