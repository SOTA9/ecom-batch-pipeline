{{ config(materialized='table', cluster_by=['source_address_id']) }}

WITH base AS (
    SELECT DISTINCT
        address_id AS source_address_id,
        country_code,
        region,
        city,
        postal_code
    FROM {{ ref('stg_addresses') }}
)

SELECT
    {{ surrogate_key("cast(source_address_id as string)") }} AS geography_key,
    source_address_id,
    country_code,
    region,
    city,
    postal_code
FROM base

UNION ALL

SELECT -1, -1, 'XX', 'Unknown', 'Unknown', 'Unknown'
