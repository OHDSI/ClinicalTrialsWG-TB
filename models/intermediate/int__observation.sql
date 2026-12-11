WITH raw_events AS (
    SELECT
        usubjid
        , aeseq
        , aestdy AS event_stdy
        , visitnum
        , target_concept_id AS observation_concept_id
        , {{ dbt.concat(["'AETERM='", "aeterm"]) }} AS observation_source_value
        , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS value_as_concept_id
        , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS value_as_string
        , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS value_source_value
        , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS qualifier_concept_id
        , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS qualifier_source_value
    FROM {{ ref('int__adverse_event') }}
    WHERE target_domain_id = 'Observation'

    UNION ALL

    SELECT
        mh.usubjid
        , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS aeseq
        , COALESCE(mh.mhstdy, mh.mhdy) AS event_stdy
        , mh.visitnum
        , 1340204 AS observation_concept_id -- History of event
        , mh.mhterm AS observation_source_value
        , stcm.target_concept_id AS value_as_concept_id
        , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS value_as_string
        , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS value_source_value
        , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS qualifier_concept_id
        , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS qualifier_source_value
    FROM {{ ref('stg_sdtm__mh') }} AS mh
    LEFT JOIN {{ ref('stg_stcm__source_to_concept_map')}} AS stcm
        ON
            mh.mhterm = stcm.source_code
            AND stcm.source_vocabulary_id = 'MHTERM'

    UNION ALL

    SELECT
        usubjid
        , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS aeseq
        , event_stdy
        , visitnum
        , observation_concept_id
        , observation_source_value
        , value_as_concept_id
        , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS value_as_string
        , value_source_value
        , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS qualifier_concept_id
        , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS qualifier_source_value
    FROM {{ ref('int__disposition')}}

    UNION ALL

    SELECT
        dm.usubjid
        , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS aeseq
        , ds.dsstdy AS event_stdy
        , ds.visitnum
        , 618771 AS observation_concept_id -- Clinical trial arm
        , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS observation_source_value
        , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS value_as_concept_id
        , {{ dbt.concat(["dm.armcd", "' | '", "dm.arm"]) }} AS value_as_string
        , {{ dbt.concat(["dm.armcd", "' | '", "dm.arm"]) }} AS value_source_value
        , 4161676 AS qualifier_concept_id -- Planned
        , 'Planned' AS qualifier_source_value
    FROM {{ ref('stg_sdtm__dm') }} AS dm
    LEFT JOIN {{ ref('stg_sdtm__ds') }} AS ds
        ON
            dm.usubjid = ds.usubjid
            AND ds.dscat = 'PROTOCOL MILESTONE'
            AND ds.dsdecod = 'RANDOMIZED'
            AND ds.dsterm = 'RANDOMIZED'
)

, events AS (
    SELECT
        ROW_NUMBER() OVER (
            ORDER BY
                per.person_id
                , raw_events.event_stdy
                , raw_events.observation_concept_id
                , raw_events.observation_source_value
                , raw_events.value_as_concept_id
                , raw_events.value_as_string
                , raw_events.aeseq
                , vo.visit_occurrence_id
        ) AS observation_id
        , per.person_id
        , {{ study_day_to_date("raw_events.event_stdy") }} AS observation_date
        , raw_events.observation_source_value
        , raw_events.observation_concept_id
        , raw_events.value_as_concept_id
        , raw_events.value_as_string
        , raw_events.qualifier_concept_id
        , raw_events.qualifier_source_value
        , raw_events.value_source_value
        , vo.visit_occurrence_id
        , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS observation_event_id
        , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS obs_event_field_concept_id
        , raw_events.usubjid
        , raw_events.aeseq
    FROM raw_events
    LEFT JOIN {{ ref('int__person') }} AS per
        ON raw_events.usubjid = per.person_source_value
    LEFT JOIN {{ ref('int__visit_occurrence') }} AS vo
        ON
            raw_events.visitnum = vo.visitnum
            AND per.person_id = vo.person_id
)

-- AE records that modifier rows link to (see AE_INSTRUCTIONS.md §3)
, ae_events AS (
    SELECT
        co.condition_occurrence_id AS event_id
        , 1147127 AS event_field_concept_id -- condition_occurrence.condition_occurrence_id
        , co.person_id
        , co.visit_occurrence_id
        , ae.aestdy
        , ae.aeendy
        , ae.aeser
        , ae.aesev
        , ae.aeout
        , ae.aerel
    FROM {{ ref('int__adverse_event') }} AS ae
    INNER JOIN {{ ref('int__condition_occurrence') }} AS co
        ON
            ae.usubjid = co.usubjid
            AND ae.aeseq = co.aeseq
            AND ae.target_concept_id = co.condition_concept_id
    WHERE ae.target_domain_id = 'Condition'

    UNION ALL

    SELECT
        ev.observation_id AS event_id
        , 1147165 AS event_field_concept_id -- observation.observation_id
        , ev.person_id
        , ev.visit_occurrence_id
        , ae.aestdy
        , ae.aeendy
        , ae.aeser
        , ae.aesev
        , ae.aeout
        , ae.aerel
    FROM {{ ref('int__adverse_event') }} AS ae
    INNER JOIN events AS ev
        ON
            ae.usubjid = ev.usubjid
            AND ae.aeseq = ev.aeseq
            AND ae.target_concept_id = ev.observation_concept_id
    WHERE ae.target_domain_id = 'Observation'
)

-- AEREL applies to the whole study regimen, so every study drug ingredient the subject
-- received is suspected. Link each to its closest EX exposure on or before AE onset.
, suspected_drug_exposures AS (
    SELECT
        de.drug_exposure_id
        , ae.person_id
        , ae.visit_occurrence_id
        , ae.aestdy
        , de.drug_source_value
        , ROW_NUMBER() OVER (
            PARTITION BY ae.event_field_concept_id, ae.event_id, ca.ancestor_concept_id
            ORDER BY de.drug_exposure_start_date DESC, de.drug_exposure_id DESC
        ) AS exposure_rank
    FROM ae_events AS ae
    INNER JOIN {{ ref('int__drug_exposure') }} AS de
        ON
            ae.person_id = de.person_id
            AND de.source_domain = 'EX'
            AND de.drug_exposure_start_date <= {{ study_day_to_date("ae.aestdy") }}
    INNER JOIN {{ ref('stg_vocabulary__concept_ancestor') }} AS ca
        ON de.drug_concept_id = ca.descendant_concept_id
    INNER JOIN {{ ref('stg_vocabulary__concept') }} AS ingredient
        ON
            ca.ancestor_concept_id = ingredient.concept_id
            AND ingredient.vocabulary_id = 'RxNorm'
            AND ingredient.concept_class_id = 'Ingredient'
    WHERE ae.aerel <> 'NOT RELATED'
)

-- TODO AEREL (custom causality concepts TBD), AETOXGR (grading scale unconfirmed),
-- and AEOUT recovered/recovering values (concepts not in loaded vocabulary)
, ae_modifiers AS (
    SELECT
        drug_exposure_id AS event_id
        , 1147094 AS event_field_concept_id -- drug_exposure.drug_exposure_id
        , person_id
        , visit_occurrence_id
        , aestdy AS event_stdy
        , 441207 AS observation_concept_id -- Adverse reaction to drug
        , drug_source_value AS observation_source_value
    FROM suspected_drug_exposures
    WHERE exposure_rank = 1

    UNION ALL

    SELECT
        event_id
        , event_field_concept_id
        , person_id
        , visit_occurrence_id
        , aestdy AS event_stdy
        , 441207 AS observation_concept_id -- Adverse reaction to drug
        , 'DOMAIN AE' AS observation_source_value
    FROM ae_events

    UNION ALL

    SELECT
        event_id
        , event_field_concept_id
        , person_id
        , visit_occurrence_id
        , aestdy AS event_stdy
        , 4158959 AS observation_concept_id -- Serious reportable event
        , 'AESER=Y' AS observation_source_value
    FROM ae_events
    WHERE aeser = 'Y'

    UNION ALL

    SELECT
        event_id
        , event_field_concept_id
        , person_id
        , visit_occurrence_id
        , aestdy AS event_stdy
        , CASE aesev
            WHEN 'MILD' THEN 4116992
            WHEN 'MODERATE' THEN 4285732
            WHEN 'SEVERE' THEN 4087703
        END AS observation_concept_id
        , {{ dbt.concat(["'AESEV='", "aesev"]) }} AS observation_source_value
    FROM ae_events
    WHERE aesev IN ('MILD', 'MODERATE', 'SEVERE')

    UNION ALL

    SELECT
        event_id
        , event_field_concept_id
        , person_id
        , visit_occurrence_id
        , COALESCE(aeendy, aestdy) AS event_stdy
        , CASE aeout
            WHEN 'FATAL' THEN 4236718 -- Adverse incident resulting in death
            WHEN 'NOT RECOVERED/NOT RESOLVED' THEN 4221564 -- Not recovering from
        END AS observation_concept_id
        , {{ dbt.concat(["'AEOUT='", "aeout"]) }} AS observation_source_value
    FROM ae_events
    WHERE aeout IN ('FATAL', 'NOT RECOVERED/NOT RESOLVED')
)

SELECT
    observation_id
    , person_id
    , observation_date
    , observation_source_value
    , observation_concept_id
    , value_as_concept_id
    , value_as_string
    , qualifier_concept_id
    , qualifier_source_value
    , value_source_value
    , visit_occurrence_id
    , observation_event_id
    , obs_event_field_concept_id
FROM events

UNION ALL

SELECT
    (SELECT MAX(observation_id) FROM events)
    + ROW_NUMBER() OVER (
        ORDER BY person_id, event_field_concept_id, event_id, observation_concept_id, event_stdy
    ) AS observation_id
    , person_id
    , {{ study_day_to_date("event_stdy") }} AS observation_date
    , observation_source_value
    , observation_concept_id
    , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS value_as_concept_id
    , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS value_as_string
    , {{ dbt.cast("NULL", api.Column.translate_type("integer")) }} AS qualifier_concept_id
    , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS qualifier_source_value
    , {{ dbt.cast("NULL", api.Column.translate_type("string")) }} AS value_source_value
    , visit_occurrence_id
    , event_id AS observation_event_id
    , event_field_concept_id AS obs_event_field_concept_id
FROM ae_modifiers
