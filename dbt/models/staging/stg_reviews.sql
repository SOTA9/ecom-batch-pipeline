{{
    config(
        materialized='incremental',
        incremental_strategy='insert_overwrite',
        partition_by={'field': 'review_date', 'data_type': 'date'},
        cluster_by=['product_id']
    )
}}

SELECT
    id AS review_id,
    product_id,
    customer_id,
    rating,
    review_text,
    created_at AS created_at_utc,
    DATE(created_at) AS review_date
FROM {{ source('raw_ecommerce', 'raw_postgres_reviews') }}
{% if is_incremental() %}
WHERE DATE(created_at) >= DATE_SUB(CURRENT_DATE(), INTERVAL {{ var('late_arrival_lookback_days') }} DAY)
{% endif %}
QUALIFY ROW_NUMBER() OVER (PARTITION BY id ORDER BY _ingested_at DESC) = 1
