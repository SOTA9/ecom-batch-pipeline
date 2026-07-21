{% macro surrogate_key(column_expr) %}
    {#-
        Deterministic BigQuery-native surrogate key generator.
        Use FARM_FINGERPRINT (not MD5/dbt_utils.generate_surrogate_key) for
        Gold dimension/fact keys: it returns a native INT64, which clusters
        and joins far more cheaply in BigQuery than a STRING hash.

        Usage:
          {{ surrogate_key("customer_id") }}                              -- Type 1 dim
          {{ surrogate_key("concat(cast(customer_id as string), '|', cast(valid_from as string))") }}  -- Type 2 dim
    -#}
    CAST(FARM_FINGERPRINT({{ column_expr }}) AS INT64)
{% endmacro %}
