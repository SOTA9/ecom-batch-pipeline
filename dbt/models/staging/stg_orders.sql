{{
    config(
        materialized='incremental',
        unique_key='order_id',
        incremental_strategy='merge',
        partition_by={'field': 'order_date', 'data_type': 'date'},
        cluster_by=['customer_id', 'status'],
        on_schema_change='append_new_columns'
    )
}}

WITH source AS (
    SELECT *
    FROM {{ source('raw_ecommerce', 'raw_postgres_orders') }}
    {% if is_incremental() %}
    WHERE _ingested_date >= DATE_SUB(CURRENT_DATE(), INTERVAL {{ var('late_arrival_lookback_days') }} DAY)
    {% endif %}
),

deduped AS (
    -- Idempotent dedup: keep the latest version of each order
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY id
            ORDER BY updated_at DESC, _ingested_at DESC
        ) AS _rn
    FROM source
),

cleaned AS (
    SELECT
        id AS order_id,
        customer_id,
        UPPER(TRIM(status)) AS status,
        SAFE_CAST(total_amount AS NUMERIC) AS total_amount_usd,
        COALESCE(currency_code, 'USD') AS currency_code,
        shipping_address_id,
        billing_address_id,
        LOWER(TRIM(payment_method)) AS payment_method,
        discount_code,
        DATE(created_at) AS order_date,
        created_at AS created_at_utc,
        updated_at AS updated_at_utc,
        shipped_at,
        delivered_at,
        cancelled_at,
        CASE WHEN cancelled_at IS NOT NULL THEN TRUE ELSE FALSE END AS is_cancelled,
        CASE WHEN delivered_at IS NOT NULL THEN TRUE ELSE FALSE END AS is_deleted_soft,
        TIMESTAMP_DIFF(delivered_at, created_at, HOUR) AS delivery_hours,
        _ingested_at,
        _batch_id
    FROM deduped
    WHERE _rn = 1
      AND id IS NOT NULL
      AND created_at IS NOT NULL
      AND SAFE_CAST(total_amount AS NUMERIC) >= 0
)

SELECT * FROM cleaned
