{% snapshot snap_products %}
{{
    config(
        target_schema='snapshots_ecommerce',
        unique_key='product_id',
        strategy='check',
        check_cols=['unit_price_usd', 'category_id', 'is_active'],
        invalidate_hard_deletes=True
    )
}}

SELECT
    product_id,
    sku,
    product_name,
    category_id,
    brand,
    unit_price_usd,
    cost_usd,
    is_active,
    weight_kg
FROM {{ ref('stg_products') }}

{% endsnapshot %}
