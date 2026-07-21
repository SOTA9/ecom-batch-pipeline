{{
    config(
        materialized='table',
        partition_by={'field': 'valid_from', 'data_type': 'date'},
        cluster_by=['source_customer_id', 'is_current']
    )
}}

WITH snapshot_data AS (
    SELECT
        {{ surrogate_key("concat(cast(customer_id as string), '|', cast(dbt_valid_from as string))") }} AS customer_key,
        customer_id AS source_customer_id,
        email_hash,
        full_name_hash,
        tier,
        segment,
        is_email_opt_in,
        is_active,
        country_code,
        created_at_utc AS customer_created_at,
        DATE(dbt_valid_from) AS valid_from,
        DATE(COALESCE(dbt_valid_to, TIMESTAMP '9999-12-31')) AS valid_to,
        dbt_valid_to IS NULL AS is_current
    FROM {{ ref('snap_customers') }}
)

SELECT * FROM snapshot_data

UNION ALL

SELECT
    -1 AS customer_key,
    -1 AS source_customer_id,
    CAST(NULL AS STRING) AS email_hash,
    CAST(NULL AS STRING) AS full_name_hash,
    'UNKNOWN' AS tier,
    'UNKNOWN' AS segment,
    FALSE AS is_email_opt_in,
    FALSE AS is_active,
    'XX' AS country_code,
    CAST(NULL AS TIMESTAMP) AS customer_created_at,
    DATE('1900-01-01') AS valid_from,
    DATE('9999-12-31') AS valid_to,
    TRUE AS is_current
