{% set column_names = 
    dbt_utils.get_filtered_columns_in_relation( source('sdtm', 'ex') ) 
%}


WITH cte_ex_lower AS (

    SELECT
        {{ lowercase_columns(column_names) }}
    FROM {{ source('sdtm','ex') }}
)

, cte_ex_rename AS (
-- TODO: rename columns to be human readable
    SELECT
        id
        , studyid
        , "domain"
        , usubjid
        , exseq
        , exspid
        , exlnkid
        , extrt
        , exmodify
        , exdecod
        , exmood
        , excat
        , exscat
        , exindc
        , exdose
        , exdosu
        , exdosfrm
        , exdosfrq
        , exdostot
        , exdosrgm
        , exroute
        , expstrg
        , expstrgu
        , exadj
        , CASE
            WHEN visitnum = 'NA' THEN NULL
            ELSE {{ dbt.cast("visitnum", api.Column.translate_type("integer")) }}
        END AS visitnum
        , visit
        , epoch
        , exstdtc
        , exendtc
        , exdy
        , {{ dbt.cast("exstdy", api.Column.translate_type("integer")) }} AS exstdy
        , {{ dbt.cast("exendy", api.Column.translate_type("integer")) }} AS exendy
        , exdur
        , exevintx
        , exstrtpt
        , exsttpt
        , exenrtpt
        , exentpt
        , ststudmo
        , enstudmo
        , ststudyr
        , enstudyr
        , cptadmin
        , doscptcp
        , exdostxt
        , dosunmod
        , missothr
        , exmladtc
        , exmlady
        , exmlpdtc
        , exmlpdy
        , mouthchk
        , newdose
        , rxmissed
        , rxmossed
        , selfadmin
        , selfadmn
        , wrongtx
    FROM cte_ex_lower
)

SELECT *
FROM cte_ex_rename
WHERE studyid = 'TB-1015'
