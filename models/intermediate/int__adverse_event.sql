-- One row per AE and distinct mapped target concept. Unmapped AEs default to the Condition domain.
SELECT DISTINCT
    ae.usubjid
    , {{ dbt.cast("ae.aeseq", api.Column.translate_type("integer")) }} AS aeseq
    , ae.aeterm
    , ae.aestdy
    , ae.aeendy
    , ae.visitnum
    , COALESCE(stcm.target_concept_id, 0) AS target_concept_id
    , COALESCE(stcm.target_domain_id, 'Condition') AS target_domain_id
    , ae.aeser
    , ae.aesev
    , ae.aeout
    , ae.aerel
FROM {{ ref('stg_sdtm__ae') }} AS ae
LEFT JOIN {{ ref('stg_stcm__source_to_concept_map') }} AS stcm
    ON
        ae.aeterm = stcm.source_code
        AND stcm.source_vocabulary_id = 'AETERM'
