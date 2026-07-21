{{
    config(
        materialized='incremental',
        unique_key='order_item_id',
        incremental_strategy='merge',
        partition_by={'field': '_ingested_date', 'data_type': 'date'},
        cluster_by=['order_id', 'product_id']
    )
}}

WITH source AS (
    SELECT *
    FROM {{ source('raw_ecommerce', 'raw_postgres_order_items') }}
    {% if is_incremental() %}
    WHERE _ingested_date >= DATE_SUB(CURRENT_DATE(), INTERVAL {{ var('late_arrival_lookback_days') }} DAY)
    {% endif %}
),

deduped AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY id
            ORDER BY updated_at DESC, _ingested_at DESC
        ) AS _rn
    FROM source
)

SELECT
    id AS order_item_id,
    order_id,
    product_id,
    quantity,
    SAFE_CAST(unit_price AS NUMERIC) AS unit_price_usd,
    SAFE_CAST(line_total AS NUMERIC) AS line_total_usd,
    created_at AS created_at_utc,
    updated_at AS updated_at_utc,
    _ingested_date
FROM deduped
WHERE _rn = 1
  AND id IS NOT NULL
  AND order_id IS NOT NULL
