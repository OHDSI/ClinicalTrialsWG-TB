{{ config(severity='warn') }}

-- Drug-related AEs with no study drug exposure on or before onset (AE_INSTRUCTIONS.md §3.4)
SELECT
    ae.usubjid
    , ae.aeseq
    , ae.aestdy
FROM {{ ref('int__adverse_event') }} AS ae
INNER JOIN {{ ref('int__person') }} AS per
    ON ae.usubjid = per.person_source_value
WHERE
    ae.aerel <> 'NOT RELATED'
    AND NOT EXISTS (
        SELECT 1
        FROM {{ ref('int__drug_exposure') }} AS de
        WHERE
            de.person_id = per.person_id
            AND de.source_domain = 'EX'
            AND de.drug_exposure_start_date <= {{ study_day_to_date("ae.aestdy") }}
    )
