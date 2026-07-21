{{
    config(
        materialized='table',
        partition_by={'field': 'valid_from', 'data_type': 'date'},
        cluster_by=['source_product_id', 'is_current']
    )
}}

WITH snapshot_data AS (
    SELECT
        {{ surrogate_key("concat(cast(product_id as string), '|', cast(dbt_valid_from as string))") }} AS product_key,
        product_id AS source_product_id,
        sku,
        product_name,
        category_id,
        brand,
        unit_price_usd,
        cost_usd,
        is_active,
        weight_kg,
        DATE(dbt_valid_from) AS valid_from,
        DATE(COALESCE(dbt_valid_to, TIMESTAMP '9999-12-31')) AS valid_to,
        dbt_valid_to IS NULL AS is_current
    FROM {{ ref('snap_products') }}
)

SELECT * FROM snapshot_data

UNION ALL

SELECT
    -1, -1, 'UNKNOWN', 'Unknown Product', -1, 'UNKNOWN',
    0, 0, FALSE, 0,
    DATE('1900-01-01'), DATE('9999-12-31'), TRUE
