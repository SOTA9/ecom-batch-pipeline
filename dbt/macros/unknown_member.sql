{% macro unknown_member(columns) %}
    {#-
        columns: list of dicts [{name: 'customer_key', value: '-1'}, ...]
        Renders a single-row SELECT that becomes the UNION ALL'd "Unknown"
        member of a dimension, so fact tables never produce a NULL/broken
        join when a foreign key is orphaned or late-arriving. Orphaned FKs
        in fact tables should COALESCE(..., -1) to this member.
    -#}
    SELECT
    {% for col in columns %}
        {{ col.value }} AS {{ col.name }}{{ "," if not loop.last }}
    {% endfor %}
{% endmacro %}
