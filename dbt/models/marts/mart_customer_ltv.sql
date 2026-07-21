{{ config(materialized='table', cluster_by=['customer_key']) }}

WITH customer_orders AS (
    SELECT
        customer_key,
        MIN(order_date) AS first_order_date,
        MAX(order_date) AS last_order_date,
        COUNT(DISTINCT order_id) AS lifetime_orders,
        SUM(total_amount_usd) AS lifetime_revenue_usd
    FROM {{ ref('fct_orders') }}
    WHERE customer_key != -1
      AND is_cancelled = FALSE
    GROUP BY customer_key
),

scored AS (
    SELECT
        co.*,
        DATE_DIFF(CURRENT_DATE(), co.last_order_date, DAY) AS recency_days,
        SAFE_DIVIDE(co.lifetime_revenue_usd, NULLIF(co.lifetime_orders, 0)) AS avg_order_value_usd,
        -- Quartile 4 = best (most recent / most frequent / highest spend)
        NTILE(4) OVER (ORDER BY DATE_DIFF(CURRENT_DATE(), co.last_order_date, DAY) DESC) AS recency_quartile,
        NTILE(4) OVER (ORDER BY co.lifetime_orders ASC) AS frequency_quartile,
        NTILE(4) OVER (ORDER BY co.lifetime_revenue_usd ASC) AS monetary_quartile
    FROM customer_orders co
)

SELECT
    s.customer_key,
    dc.source_customer_id,
    dc.tier,
    dc.segment AS crm_segment,
    s.first_order_date,
    s.last_order_date,
    s.lifetime_orders,
    s.lifetime_revenue_usd,
    s.avg_order_value_usd,
    s.recency_days,
    s.recency_quartile,
    s.frequency_quartile,
    s.monetary_quartile,
    -- Plain-language RFM segment: the actual deliverable for a marketer
    CASE
        WHEN s.recency_quartile >= 3 AND s.frequency_quartile >= 3 AND s.monetary_quartile >= 3 THEN 'Champions'
        WHEN s.recency_quartile <= 2 AND s.frequency_quartile >= 3 AND s.monetary_quartile >= 3 THEN 'At Risk'
        WHEN s.recency_quartile >= 3 AND s.frequency_quartile <= 2 THEN 'New / Growing'
        WHEN s.recency_quartile <= 2 AND s.frequency_quartile <= 2 AND s.monetary_quartile <= 2 THEN 'Lost'
        ELSE 'Needs Attention'
    END AS rfm_segment,
    CURRENT_DATE() AS as_of_date
FROM scored s
LEFT JOIN {{ ref('dim_customer') }} dc
    ON s.customer_key = dc.customer_key AND dc.is_current = TRUE