{{
    config(
        materialized='incremental',
        unique_key='address_id',
        incremental_strategy='merge',
        cluster_by=['customer_id']
    )
}}

WITH source AS (
    SELECT *
    FROM {{ source('raw_ecommerce', 'raw_postgres_addresses') }}
    {% if is_incremental() %}
    WHERE _ingested_date >= DATE_SUB(CURRENT_DATE(), INTERVAL {{ var('late_arrival_lookback_days') }} DAY)
    {% endif %}
),

deduped AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY id ORDER BY updated_at DESC, _ingested_at DESC
        ) AS _rn
    FROM source
)

SELECT
    id AS address_id,
    customer_id,
    UPPER(country_code) AS country_code,
    region,
    city,
    postal_code,
    updated_at AS updated_at_utc
FROM deduped
WHERE _rn = 1
  AND id IS NOT NULL
