WITH exposures AS (
    SELECT
        cm.usubjid
        , 'CM' AS source_domain
        , {{ dbt.cast("cm.cmseq", api.Column.translate_type("integer")) }} AS source_seq
        , cm.visitnum
        , cm.cmstdy AS start_stdy
        , cm.cmendy AS end_stdy
        , cm.cm_concat AS drug_source_value
        , stcm.target_concept_id AS drug_concept_id
        , dr.concept_id AS route_concept_id
        , cm.cmroute AS route_source_value
        , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS dose_unit_source_value
    FROM {{ ref('stg_sdtm__cm') }} AS cm
    LEFT JOIN {{ ref('stg_stcm__source_to_concept_map')}} AS stcm
        ON
            cm.cm_concat = stcm.source_code
            AND stcm.source_vocabulary_id = 'TB1015_CM'
    LEFT JOIN {{ ref('stg_stcm__drug_route')}} AS dr
        ON UPPER(TRIM(cm.cmroute)) = dr.route

    UNION ALL

    SELECT
        ex.usubjid
        , 'EX' AS source_domain
        , {{ dbt.cast("ex.exseq", api.Column.translate_type("integer")) }} AS source_seq
        , ex.visitnum
        , ex.exstdy AS start_stdy
        , ex.exendy AS end_stdy
        , {{ dbt.concat(["'EXTRT='", "ex.extrt"]) }} AS drug_source_value
        , stcm.target_concept_id AS drug_concept_id
        , dr.concept_id AS route_concept_id
        , {{ dbt.concat(["'EXROUTE='", "ex.exroute"]) }} AS route_source_value
        , {{ dbt.concat([
            "'EXDOSE+EXDOSU='",
            dbt.cast("ex.exdose", api.Column.translate_type("string")),
            "' '",
            "ex.exdosu"
        ]) }} AS dose_unit_source_value
    FROM {{ ref('stg_sdtm__ex') }} AS ex
    LEFT JOIN {{ ref('stg_stcm__source_to_concept_map')}} AS stcm
        ON
            ex.extrt = stcm.source_code
            AND stcm.source_vocabulary_id = 'TB1015_EX'
    LEFT JOIN {{ ref('stg_stcm__drug_route')}} AS dr
        ON UPPER(TRIM(ex.exroute)) = dr.route
)

, dated_exposures AS (
    SELECT
        *
        , {{ study_day_to_date("start_stdy") }} AS drug_exposure_start_date
        -- TODO add proper THEMIS imputation rules for missing end days
        , {{ study_day_to_date("COALESCE(end_stdy, start_stdy)") }} AS drug_exposure_end_date
    FROM exposures
)

SELECT
    ROW_NUMBER() OVER (
        ORDER BY per.person_id, de.drug_exposure_start_date, de.source_domain, de.source_seq
    ) AS drug_exposure_id
    , per.person_id
    , de.drug_exposure_start_date
    , de.drug_exposure_end_date
    , de.drug_source_value
    , de.drug_concept_id
    , CASE
        WHEN de.end_stdy IS NOT NULL
            THEN {{ dbt.datediff("de.drug_exposure_start_date", "de.drug_exposure_end_date", "day") }} + 1
    END AS days_supply
    , de.route_concept_id
    , de.route_source_value
    , de.dose_unit_source_value
    , vo.visit_occurrence_id
    , de.source_domain
FROM dated_exposures AS de
LEFT JOIN {{ ref('int__person') }} AS per
    ON de.usubjid = per.person_source_value
LEFT JOIN {{ ref('int__visit_occurrence') }} AS vo
    ON
        de.visitnum = vo.visitnum
        AND per.person_id = vo.person_id
