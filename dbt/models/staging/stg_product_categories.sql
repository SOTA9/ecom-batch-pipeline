{{ config(materialized='table') }}

WITH deduped AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY id ORDER BY _ingested_at DESC
        ) AS _rn
    FROM {{ source('raw_ecommerce', 'raw_postgres_product_categories') }}
)

SELECT
    id AS category_id,
    category_name,
    parent_category,
    updated_at AS updated_at_utc
FROM deduped
WHERE _rn = 1
