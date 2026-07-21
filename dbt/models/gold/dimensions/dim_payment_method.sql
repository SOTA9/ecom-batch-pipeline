{{ config(materialized='table') }}

SELECT
    {{ surrogate_key("payment_method") }} AS payment_method_key,
    payment_method,
    display_name
FROM {{ ref('payment_methods') }}

UNION ALL

SELECT -1, 'unknown', 'Unknown'
