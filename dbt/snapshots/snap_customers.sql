{% snapshot snap_customers %}
{#
    Deliberately excludes noisy columns (e.g. last_login) that would
    otherwise create a new SCD2 row on every run see
    docs/architecture.md anti-patterns section.
#}
{{
    config(
        target_schema='snapshots_ecommerce',
        unique_key='customer_id',
        strategy='check',
        check_cols=['tier', 'segment', 'is_email_opt_in', 'is_active'],
        invalidate_hard_deletes=True
    )
}}

SELECT
    customer_id,
    email_hash,
    full_name_hash,
    tier,
    segment,
    is_email_opt_in,
    is_active,
    country_code,
    created_at_utc
FROM {{ ref('stg_customers') }}

{% endsnapshot %}