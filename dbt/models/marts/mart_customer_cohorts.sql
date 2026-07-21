-- Monthly acquisition-cohort retention mart

{{ config(materialized='table', cluster_by=['cohort_month']) }}

WITH first_order AS (
    SELECT
        customer_key,
        DATE_TRUNC(MIN(order_date), MONTH) AS cohort_month
    FROM {{ ref('fct_orders') }}
    WHERE customer_key != -1
    GROUP BY customer_key
),

orders_by_month AS (
    SELECT
        customer_key,
        DATE_TRUNC(order_date, MONTH) AS order_month,
        SUM(total_amount_usd) AS revenue_usd
    FROM {{ ref('fct_orders') }}
    WHERE customer_key != -1
    GROUP BY customer_key, order_month
)

SELECT
    fo.cohort_month,
    ob.order_month,
    DATE_DIFF(ob.order_month, fo.cohort_month, MONTH) AS months_since_acquisition,
    COUNT(DISTINCT ob.customer_key) AS active_customers,
    SUM(ob.revenue_usd) AS cohort_revenue_usd
FROM first_order fo
JOIN orders_by_month ob ON fo.customer_key = ob.customer_key
GROUP BY 1, 2, 3

