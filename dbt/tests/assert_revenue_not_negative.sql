SELECT order_id, total_amount_usd
FROM {{ ref('fct_orders') }}
WHERE total_amount_usd < 0
