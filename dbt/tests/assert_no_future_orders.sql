SELECT order_id, created_at_utc
FROM {{ ref('fct_orders') }}
WHERE created_at_utc > CURRENT_TIMESTAMP()
