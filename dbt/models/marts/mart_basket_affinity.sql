{{ config(materialized='table', cluster_by=['product_key_a']) }}

WITH order_products AS (
    SELECT DISTINCT order_key, product_key
    FROM {{ ref('fct_order_items') }}
    WHERE product_key != -1
),

pairs AS (
    SELECT
        a.product_key AS product_key_a,
        b.product_key AS product_key_b,
        COUNT(DISTINCT a.order_key) AS co_occurrence_orders
    FROM order_products a
    JOIN order_products b
        ON a.order_key = b.order_key
        AND a.product_key < b.product_key   -- avoids self-pairs and duplicate mirrored pairs
    GROUP BY 1, 2
),

product_order_counts AS (
    SELECT product_key, COUNT(DISTINCT order_key) AS order_count
    FROM order_products
    GROUP BY product_key
),

total_orders AS (
    SELECT COUNT(DISTINCT order_key) AS total FROM order_products
)

SELECT
    p.product_key_a,
    dp_a.product_name AS product_name_a,
    p.product_key_b,
    dp_b.product_name AS product_name_b,
    p.co_occurrence_orders,
    SAFE_DIVIDE(p.co_occurrence_orders, t.total) AS support,
    SAFE_DIVIDE(p.co_occurrence_orders, oc_a.order_count) AS confidence_a_implies_b,
    SAFE_DIVIDE(p.co_occurrence_orders, oc_b.order_count) AS confidence_b_implies_a,
    CURRENT_TIMESTAMP() AS _refreshed_at
FROM pairs p
CROSS JOIN total_orders t
JOIN product_order_counts oc_a ON p.product_key_a = oc_a.product_key
JOIN product_order_counts oc_b ON p.product_key_b = oc_b.product_key
LEFT JOIN {{ ref('dim_product') }} dp_a ON p.product_key_a = dp_a.product_key AND dp_a.is_current = TRUE
LEFT JOIN {{ ref('dim_product') }} dp_b ON p.product_key_b = dp_b.product_key AND dp_b.is_current = TRUE
QUALIFY ROW_NUMBER() OVER (PARTITION BY p.product_key_a ORDER BY p.co_occurrence_orders DESC) <= 10