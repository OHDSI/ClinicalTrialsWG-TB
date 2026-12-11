{% macro dateadd(datepart, interval, from_date_or_timestamp) %}
    {% if target.type == 'duckdb' %}
        -- Custom logic for DuckDB
        {% if datepart == 'day' %}
            CAST(date_add(DATE {{ from_date_or_timestamp }}, interval ({{ interval }}) day) AS DATE)
        {% elif datepart == 'month' %}
            CAST(date_add(DATE {{ from_date_or_timestamp }}, interval ({{ interval }}) month) AS DATE)
        {% elif datepart == 'year' %}
            CAST(date_add(DATE {{ from_date_or_timestamp }}, interval ({{ interval }}) year) AS DATE)
        {% else %}
            {{ exceptions.raise_compiler_error("Unsupported datepart or from date for DuckDB") }}
        {% endif %}
    {% else %}
        -- Default logic for other databases
        {{ dbt.dateadd(datepart=datepart, interval=interval, from_date_or_timestamp=from_date_or_timestamp) }}
    {% endif %}
{% endmacro %}