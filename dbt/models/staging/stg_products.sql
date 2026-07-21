{{
    config(
        materialized='incremental',
        unique_key='product_id',
        incremental_strategy='merge',
        cluster_by=['product_id', 'category_id']
    )
}}

WITH source AS (
    SELECT *
    FROM {{ source('raw_ecommerce', 'raw_postgres_products') }}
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
    id AS product_id,
    sku,
    product_name,
    category_id,
    brand,
    SAFE_CAST(unit_price AS NUMERIC) AS unit_price_usd,
    SAFE_CAST(cost AS NUMERIC) AS cost_usd,
    COALESCE(is_active, TRUE) AS is_active,
    weight_kg,
    created_at AS created_at_utc,
    updated_at AS updated_at_utc
FROM deduped
WHERE _rn = 1
  AND id IS NOT NULL
