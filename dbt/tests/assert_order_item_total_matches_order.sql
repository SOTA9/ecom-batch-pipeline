SELECT o.order_id
FROM {{ ref('fct_orders') }} o
JOIN (
    SELECT order_key, SUM(line_total_usd) AS items_total
    FROM {{ ref('fct_order_items') }}
    GROUP BY order_key
) i ON o.order_key = i.order_key
WHERE ABS(o.total_amount_usd - i.items_total) > 0.10
