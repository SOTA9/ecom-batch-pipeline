{{
    config(
        materialized='incremental',
        unique_key=['product_id', 'sales_month'],
        incremental_strategy='merge',
        partition_by={'field': 'sales_month', 'data_type': 'date'},
        cluster_by=['category_id', 'product_id']
    )
}}

WITH monthly_sales AS (
    SELECT
        dp.source_product_id AS product_id,
        DATE_TRUNC(fo.order_date, MONTH) AS sales_month,
        dp.category_id,
        dp.product_name,
        dp.brand,
        dp.unit_price_usd,
        dp.cost_usd,
        SUM(foi.quantity) AS units_sold,
        SUM(foi.line_total_usd) AS revenue_usd,
        SUM(foi.quantity * dp.cost_usd) AS cost_of_goods_usd,
        COUNT(DISTINCT fo.order_id) AS distinct_orders
    FROM {{ ref('fct_order_items') }} foi
    JOIN {{ ref('fct_orders') }} fo ON foi.order_key = fo.order_key
    JOIN {{ ref('dim_product') }} dp ON foi.product_key = dp.product_key AND dp.is_current = TRUE
    {% if is_incremental() %}
    WHERE DATE_TRUNC(fo.order_date, MONTH) >= DATE_TRUNC(
        DATE_SUB(CURRENT_DATE(), INTERVAL {{ var('late_arrival_lookback_days') }} DAY), MONTH
    )
    {% endif %}
    GROUP BY 1, 2, 3, 4, 5, 6, 7
),

review_agg AS (
    SELECT
        product_id,
        DATE_TRUNC(review_date, MONTH) AS review_month,
        AVG(rating) AS avg_rating,
        COUNT(*) AS review_count
    FROM {{ ref('stg_reviews') }}
    GROUP BY 1, 2
)

SELECT
    ms.product_id,
    ms.sales_month,
    ms.category_id,
    dpc.category_name,
    ms.product_name,
    ms.brand,
    ms.units_sold,
    ms.revenue_usd,
    ms.cost_of_goods_usd,
    ms.revenue_usd - ms.cost_of_goods_usd AS gross_margin_usd,
    SAFE_DIVIDE(ms.revenue_usd - ms.cost_of_goods_usd, NULLIF(ms.revenue_usd, 0)) AS gross_margin_pct,
    ms.distinct_orders,
    SAFE_DIVIDE(ms.units_sold, NULLIF(ms.distinct_orders, 0)) AS units_per_order,
    ra.avg_rating,
    ra.review_count,
    CURRENT_TIMESTAMP() AS _refreshed_at
FROM monthly_sales ms
LEFT JOIN review_agg ra
    ON ms.product_id = ra.product_id AND ms.sales_month = ra.review_month
LEFT JOIN {{ ref('dim_product_category') }} dpc
    ON ms.category_id = dpc.source_category_id AND dpc.is_current = TRUE
