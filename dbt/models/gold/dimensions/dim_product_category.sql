{{
    config(
        materialized='table',
        cluster_by=['source_category_id', 'is_current']
    )
}}

WITH snapshot_data AS (
    SELECT
        {{ surrogate_key("concat(cast(category_id as string), '|', cast(dbt_valid_from as string))") }} AS category_key,
        category_id AS source_category_id,
        category_name,
        parent_category,
        DATE(dbt_valid_from) AS valid_from,
        DATE(COALESCE(dbt_valid_to, TIMESTAMP '9999-12-31')) AS valid_to,
        dbt_valid_to IS NULL AS is_current
    FROM {{ ref('snap_categories') }}
)

SELECT * FROM snapshot_data

UNION ALL

SELECT
    -1, -1, 'Unknown Category', 'Unknown',
    DATE('1900-01-01'), DATE('9999-12-31'), TRUE
