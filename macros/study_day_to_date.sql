{% macro study_day_to_date(study_day) %}
    {%- set reference_date = "'" ~ var('study_reference_date') ~ "'" -%}
    CASE
        WHEN {{ study_day }} > 0 THEN {{ dateadd(datepart="day", interval=study_day ~ " - 1", from_date_or_timestamp=reference_date) }}
        ELSE {{ dateadd(datepart="day", interval=study_day, from_date_or_timestamp=reference_date) }}
    END
{% endmacro %}
