{% snapshot snap_categories %}
{{
    config(
        target_schema='snapshots_ecommerce',
        unique_key='category_id',
        strategy='check',
        check_cols=['category_name', 'parent_category'],
        invalidate_hard_deletes=True
    )
}}

SELECT
    category_id,
    category_name,
    parent_category
FROM {{ ref('stg_product_categories') }}

{% endsnapshot %}
