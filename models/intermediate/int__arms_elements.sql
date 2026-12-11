SELECT
    ta.armcd AS arm_code
    , ta.arm AS arm_name
    , te.etcd AS element_code
    , te.element AS element_name
    , p.person_id AS subject_id
    , {{ study_day_to_date("se.sestdy") }} AS element_start_date
    , {{ study_day_to_date("se.seendy") }} AS element_end_date
    , MIN({{ study_day_to_date("se.sestdy") }}) OVER (PARTITION BY p.person_id, ta.armcd) AS arm_start_date
    , MAX({{ study_day_to_date("se.seendy") }}) OVER (PARTITION BY p.person_id, ta.armcd) AS arm_end_date
FROM {{ ref('stg_sdtm__dm') }} AS dm
INNER JOIN {{ ref('stg_sdtm__ta') }} AS ta
    ON dm.actarmcd = ta.armcd
INNER JOIN {{ ref('stg_sdtm__te') }} AS te
    ON ta.etcd = te.etcd
INNER JOIN {{ ref('stg_sdtm__se') }} AS se
    ON
        dm.usubjid = se.usubjid
        AND te.etcd = se.etcd
INNER JOIN {{ ref('int__person') }} AS p
    ON dm.usubjid = p.person_source_value
