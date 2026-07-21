{{
    config(
        materialized='incremental',
        unique_key='customer_id',
        incremental_strategy='merge',
        cluster_by=['customer_id']
    )
}}

WITH source AS (
    SELECT *
    FROM {{ source('raw_ecommerce', 'raw_postgres_customers') }}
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
    id AS customer_id,
    LOWER(TRIM(email)) AS email,
    TO_HEX(SHA256(LOWER(TRIM(email)))) AS email_hash,
    full_name,
    TO_HEX(SHA256(TRIM(full_name))) AS full_name_hash,
    phone,
    UPPER(COALESCE(tier, 'BRONZE')) AS tier,
    UPPER(COALESCE(segment, 'NEW')) AS segment,
    COALESCE(is_email_opt_in, FALSE) AS is_email_opt_in,
    COALESCE(is_active, TRUE) AS is_active,
    UPPER(country_code) AS country_code,
    created_at AS created_at_utc,
    updated_at AS updated_at_utc
FROM deduped
WHERE _rn = 1
  AND id IS NOT NULL
