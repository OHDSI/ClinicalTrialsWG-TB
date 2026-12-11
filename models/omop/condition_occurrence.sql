SELECT
    condition_occurrence_id
    , person_id
    , condition_concept_id
    , condition_start_date
    , {{ dbt.cast("NULL", api.Column.translate_type("timestamp")) }} AS condition_start_datetime
    , condition_end_date
    , {{ dbt.cast("NULL", api.Column.translate_type("timestamp")) }} AS condition_end_datetime
    , 32809 AS condition_type_concept_id  -- Case report form
    , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS condition_status_concept_id
    , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS stop_reason
    , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS provider_id
    , visit_occurrence_id
    , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS visit_detail_id
    , condition_source_value
    , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS condition_source_concept_id
    , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS condition_status_source_value
FROM {{ ref('int__condition_occurrence') }}
