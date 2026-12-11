SELECT
    ROW_NUMBER() OVER (
        ORDER BY per.person_id, ae.aestdy, ae.aeseq, ae.target_concept_id
    ) AS condition_occurrence_id
    , per.person_id
    , ae.target_concept_id AS condition_concept_id
    , {{ study_day_to_date("ae.aestdy") }} AS condition_start_date
    , {{ study_day_to_date("ae.aeendy") }} AS condition_end_date
    , {{ dbt.concat(["'AETERM='", "ae.aeterm"]) }} AS condition_source_value
    , vo.visit_occurrence_id
    , ae.usubjid
    , ae.aeseq
FROM {{ ref('int__adverse_event') }} AS ae
LEFT JOIN {{ ref('int__person') }} AS per
    ON ae.usubjid = per.person_source_value
LEFT JOIN {{ ref('int__visit_occurrence') }} AS vo
    ON
        ae.visitnum = vo.visitnum
        AND per.person_id = vo.person_id
WHERE ae.target_domain_id = 'Condition'
