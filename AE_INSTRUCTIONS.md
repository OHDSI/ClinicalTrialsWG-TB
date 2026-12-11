# Adverse Event ETL Convention: CDISC SDTM → OMOP CDM
 
> **Audience:** coding agents and engineers implementing the SDTM → OMOP ETL for adverse events (AEs).
> **Source:** *Topic 3: Proposal for the ETL of Adverse Events* (OHDSI Clinical Trials WG proposal, draft v10).
> **Status:** PROPOSAL / DRAFT. Several concept IDs are unverified or still pending (see [Open issues](#9-open-issues--do-not-guess)). Do not treat this file as a validated spec.
>
> **Deviations from the source document** are tagged `CHANGED` (inline in YAML as `# CHANGED: …`, in prose/tables as *(CHANGED: …)*). **Interim decisions** awaiting confirmation from the proposal author are tagged `INTERIM`. See [§10 Changelog](#10-changelog-vs-source-document).
 
---
 
## 0. Rules for agents (read first)
 
1. **Never invent concept IDs.** Use only IDs listed in this file. If a value is marked `TBD`, `VERIFY` or listed under [Open issues](#9-open-issues--do-not-guess), stop and surface it. Do not substitute a "close enough" concept.
2. **Verify every standard concept ID** against the project's loaded vocabulary (reference version: ATHENA **20260829**) before hard-coding it. Check `standard_concept = 'S'` and `invalid_reason IS NULL`. Fail loudly on mismatch.
3. **Link AE records with `*_event_id` + `*_event_field_concept_id`, not with `visit_occurrence_id`.** Visit linkage is optional and supplementary only (see §3.3).
4. **One SDTM `ae` row produces one event record plus N OBSERVATION rows** (one per populated modifier). The algorithm is in §5.
   - *(CHANGED: source always used CONDITION_OCCURRENCE.)* The event record goes to the table for the **domain of the mapped concept**: CONDITION_OCCURRENCE for Condition-domain concepts, OBSERVATION for Observation-domain concepts. Unmapped AEs go to CONDITION_OCCURRENCE with concept `0`. Modifier rows link to whichever record was created (§3.1).
   - **Every AE gets a `441207` flag row** linked to its event record. This is the only thing that marks a condition (or observation) as an AE.
   - **`INTERIM`: only drug-related AEs get a `441207` drug row** linked to a drug exposure (§4.1).
   - **`INTERIM`: link each `441207` drug row to the suspected drug's exposure closest before AE onset** (§3.4).
5. **Do not emit rows for values that this convention says not to record.** That means `AESER = N` or blank, and `AEOUT = UNKNOWN`.
6. **Use `drug_type_concept_id`, `condition_type_concept_id`, `observation_type_concept_id`, `measurement_type_concept_id` and `visit_type_concept_id` = `32809` (Case Report Form)** for all trial-derived records.
7. **Preserve source values** in `*_source_value` using the pattern `SDTMVAR=value` (e.g. `AESEV=mild`).
8. **Use CDM v5.4 table and column names.** The source proposal says "OBSERVATION_OCCURRENCE" / `observation_occurrence_id`. In CDM v5.4 these are table **`OBSERVATION`** and column **`observation_id`**. This file uses the CDM names.
---
 
## 1. Background
 
Clinical trial investigators must record every AE that occurs during a participant's time in the trial. Each AE carries attributes for:
 
- seriousness (`AESER`)
- severity (`AESEV`) and/or toxicity grade (`AETOXGR`)
- outcome (`AEOUT`)
- relatedness/causality to the study drug (`AEREL`), or to non-study treatment/product (`AERELNST` / `AERELNSP`)
AEs are recorded in **all arms**, including the comparator. They are also recorded when the suspected cause is a **non-study drug**, such as a concomitant medication.
 
Each row of SDTM `ae` is one AE. Modifier attributes are separate columns on that row.
 
**Reference standards:** ATHENA vocabulary 20260829; [CDASHIG v2.3](https://www.cdisc.org/standards/foundational/cdash) (28 Sep 2023), CDASH Model v1.3, CDASH SAE Supplement v2.0.
 
---
 
## 2. Target data model
 
| SDTM source | OMOP target | Purpose |
|---|---|---|
| `ae` row (`AETERM`, `AEDECOD`) | `CONDITION_OCCURRENCE`, or `OBSERVATION` if the mapped concept is in the Observation domain *(CHANGED: source always used CONDITION_OCCURRENCE)* | The clinical event itself |
| `ae` row (existence of AE) | `OBSERVATION` (`441207`) | Flags the condition as an AE, linked to the condition |
| `ae` row + suspected drug | `OBSERVATION` (`441207`) | Links the AE to the suspected `DRUG_EXPOSURE` |
| `AESER`, `AESEV`, `AETOXGR`, `AEREL`, `AERELNST`, `AEOUT` | `OBSERVATION` (one row each) | AE modifiers, linked to the condition |
| `lb` rows that support the diagnosis | `MEASUREMENT` | Supporting evidence, linked to the condition |
| `ex` (study drug), `cm` (con-med) | `DRUG_EXPOSURE` | Exposures that the AE may be attributed to |
| `AEHOSP = Y` | `VISIT_OCCURRENCE` (`8717` inpatient hospital) | Hospitalization caused by the AE |
| `AEOUT = FATAL` / `AEDTH = Y` / `ds` death | `DEATH` | Fatality |
| `sv` early withdrawal | `VISIT_OCCURRENCE` (`42528936`) | Trial early withdrawal |
 
### Concept mapping for the condition
 
- Map the CONDITION_OCCURRENCE from `AETERM` (verbatim CRF term), and use `AEDECOD` (the CDISC/MedDRA-standardized term) as a second signal. When finding the best OHDSI semantic match, look at **both** columns.
- `condition_source_value = 'AETERM=<value>'`.
---
 
## 3. Linkage convention
 
### 3.1 Field concept IDs
 
| Constant | Concept ID | Meaning |
|---|---|---|
| `FIELD_CONDITION_OCCURRENCE_ID` | `1147127` | `condition_occurrence.condition_occurrence_id` *(CHANGED: source had `1147663`, a CDM v6.0 field concept; `1147127` is the CDM v5.4 field concept)* |
| `FIELD_DRUG_EXPOSURE_ID` | `1147094` | `drug_exposure.drug_exposure_id` *(CHANGED: source had `1147707`, a CDM v6.0 field concept; `1147094` is the CDM v5.4 field concept)* |
| `FIELD_OBSERVATION_ID` | `1147165` | `observation.observation_id` (CDM v5.4). Used to link modifier rows to AEs whose event record is in OBSERVATION. *(CHANGED: added)* |
| `ADVERSE_REACTION_TO_DRUG` | `441207` | Adverse reaction to drug |
| `TYPE_CRF` | `32809` | Case Report Form |
| `SERIOUS_REPORTABLE_EVENT` | `4158959` | Serious reportable event *(CHANGED: source listed conflicting IDs; confirmed 4158959)* |
 
### 3.2 Link patterns
 
```
CONDITION_OCCURRENCE (condition_occurrence_id = C)
  ▲
  ├── OBSERVATION  concept=441207            event_id=C  field=1147127   ← "this condition is an AE" (every AE)
  ├── OBSERVATION  concept=<seriousness>     event_id=C  field=1147127
  ├── OBSERVATION  concept=<severity|grade>  event_id=C  field=1147127
  ├── OBSERVATION  concept=<causality>       event_id=C  field=1147127
  ├── OBSERVATION  concept=<outcome>         event_id=C  field=1147127
  └── MEASUREMENT  concept=<lab>   measurement_event_id=C  meas_event_field_concept_id=1147127

OBSERVATION (observation_id = O; AE mapped to an Observation-domain concept)   ← CHANGED: added
  ▲
  └── same rows as for CONDITION_OCCURRENCE above, with event_id=O  field=1147165
 
DRUG_EXPOSURE (drug_exposure_id = D)
  ▲
  └── OBSERVATION  concept=441207            event_id=D  field=1147094   ← "AE associated with this drug" (INTERIM: drug-related AEs only; closest prior exposure)
```
 
Column names:
 
- OBSERVATION: `observation_event_id`, `obs_event_field_concept_id`
- MEASUREMENT: `measurement_event_id`, `meas_event_field_concept_id`
### 3.3 Why not `visit_occurrence_id`?
 
You may also populate `visit_occurrence_id` (the visit that matches the record's study day) as extra linkage. It is **not sufficient on its own**:
 
- When several AEs occur on the same study day, the visit cannot tell you which observations or measurements belong to which AE.
- When one AE spans several days or visits, there is no single visit to link to.
The `*_event_id` pattern links records unambiguously. Always populate it.
 
### 3.4 Which drug exposure to link (`INTERIM`)
 
> Pending clarification from the proposal author. The source does not state a rule.
 
For each suspected drug (study drug from `ex`, or con-med named in `AERELNST`/`AERELNSP` from `cm`), link the **single closest exposure before AE onset**:
 
```sql
-- per AE condition C, per suspected drug
SELECT drug_exposure_id
FROM drug_exposure
WHERE person_id = :person_id
  AND <exposure belongs to the suspected drug>
  AND drug_exposure_start_date <= :condition_start_date
ORDER BY drug_exposure_start_date DESC, drug_exposure_id DESC
LIMIT 1;
```
 
- "Belongs to the suspected drug" is matched at **ingredient** level (via `concept_ancestor`), not clinical-drug level, so different strengths/forms of the same drug are candidates.
- If no exposure starts on or before AE onset, emit no drug row and log a warning.
- See §11 for how this is applied to TB-1015.
---
 
## 4. Modifier mapping tables
 
All rows below go to `OBSERVATION.observation_concept_id` and link to the AE's event record (`obs_event_field_concept_id = 1147127` for a condition, or `1147165` for an observation; see §3.1).
 
### 4.1 AE flag and drug rows
 
Two kinds of `441207` (adverse reaction to drug) rows:
 
- **Flag row**, linked to the condition (`1147127`). Emitted for **every AE**, once per AE. It is the only marker that a condition came from the AE domain, so it is needed even when no drug is implicated.
- **Drug row**, linked to a drug exposure (`1147094`). **`INTERIM`:** emitted only for drug-related AEs, one per suspected drug. Pending clarification from the proposal author.
| Condition | Flag row | Drug row(s) |
|---|---|---|
| `AEREL` is any value other than `NOT RELATED` (RELATED, PROBABLY, POSSIBLY, UNLIKELY) | Yes | Study-drug exposure |
| `AERELNST` / `AERELNSP` implicates a non-study drug | Yes | That con-med's exposure |
| `AEREL = NOT RELATED` and no non-study drug implicated | Yes | None |
| `AEREL` blank and no non-study drug implicated | Yes | None (log for review) |
 
> **Semantic caveat:** `441207` means *adverse reaction to drug*, which implies drug causation. Using it as the flag for AEs judged not related to any drug follows the source text ("an OBSERVATION record should capture the concept that the condition is an adverse event") but stretches the concept's meaning. See issue #4.
 
### 4.2 Seriousness: `AESER` (CDISC C53252)
 
| AESER | Action | observation_concept_id |
|---|---|---|
| `Y` | Emit row | `4158959` Serious reportable event *(CHANGED: source listed 41958959 / 4185959 / 4158959; confirmed 4158959)* |
| `N` | **Do not emit** | n/a |
| blank | **Do not emit** | n/a |
 
Rationale: CDISC controlled terminology has no "unknown" for AESER, so `N`/blank means non-serious. Non-serious status is inferred from the presence of the `441207` flag row and the absence of `4158959`.
 
> **Context (SAE definition):** an AE is serious if it causes or prolongs hospitalization, causes significant disability, causes a birth defect, results in death, or is medically significant enough to need intervention to prevent those outcomes. Sponsors must report life-threatening SAEs to regulators and ethics committees within 7 days and other SAEs within 15 days. Every SAE is reportable, which is why it maps to "serious reportable event".
 
### 4.3 Severity: `AESEV`
 
Seriousness and severity are **different concepts**. For example, a severe headache is usually not serious. These concepts sit under the "Severities" hierarchy.
 
| AESEV | CDISC code | Athena description | observation_concept_id |
|---|---|---|---|
| `MILD` | C41338 | Mild (severity) | `4116992` |
| `MODERATE` | C41339 | Moderate severity | `4285732` |
| `SEVERE` | C41340 | Severe (severity) | `4087703` |
 
### 4.4 Toxicity grade: `AETOXGR` (CTCAE)
 
Applies only when the define.xml shows that the grading scale is **CTCAE**. For any other scale, stop and surface it (no mapping is defined).
 
CTCAE defines grade criteria per AE type and often requires objective lab results. Load those lab results as MEASUREMENT records linked to the condition (§3.2).
 
| AETOXGR | CDISC term | CDISC code | Athena description | observation_concept_id |
|---|---|---|---|---|
| `1` | Grade 1 mild | C41338 | CTCAE Grade 1 | `763790` (VERIFY) |
| `2` | Grade 2 moderate | C41339 *(CHANGED: source had C41389, an apparent typo of the Moderate code)* | CTCAE Grade 2 | `765927` (VERIFY) |
| `3` | Grade 3 severe | C41340 | CTCAE Grade 3 | `763791` (VERIFY) |
| `4` | Grade 4 life threatening | C41337 (VERIFY) | CTCAE Grade 4 | `765765` (VERIFY) |
| `5` | Grade 5 fatal | C48275 | CTCAE Grade 5 | `765766` |
 
### 4.5 Causality to study drug: `AEREL`
 
Standard concepts are **not yet available**. The proposal will request them from the OHDSI Vocabulary Team. Until then, use **custom concepts** (`concept_id >= 2000000000`) defined in the project's custom vocabulary or `source_to_concept_map`. Do not hard-code made-up IDs inline.
 
| AEREL | NCI code | Intended description | observation_concept_id |
|---|---|---|---|
| `RELATED` | C53260 | Causality – Related | `TBD` (custom) |
| `PROBABLY RELATED` | C53259 | Causality – Probably related | `TBD` (custom) |
| `POSSIBLY RELATED` | C53258 | Causality – Possibly related | `TBD` (custom) |
| `UNLIKELY RELATED` | C53257 | Causality – Unlikely related | `TBD` (custom) |
| `NOT RELATED` | C53256 | Causality – Not related | `TBD` (custom) |
 
Clinical meaning, for reference:
 
- **Related:** a well-known AE for the drug, or one that resolves on dechallenge and recurs on rechallenge.
- **Probably related:** highly suspected.
- **Possibly related:** other factors, such as environment, may be implicated.
- **Unlikely related:** a more probable cause exists.
- **Not related:** attributable to another cause.
### 4.6 Causality to non-study treatment/product: `AERELNST` (C83210) / `AERELNSP`
 
These record causality to a **non-study treatment** (e.g. a concomitant medication) or a **non-study product**. Map as follows (see Example 3):
 
- Emit a `441207` OBSERVATION linked to the **con-med's** `DRUG_EXPOSURE` (`field = 1147094`).
- Emit a causality OBSERVATION (custom concept) linked to the condition.
- Put the `AERELNST` text in `observation_source_value`.
The vocabulary for free-text values such as "Likely related to loperamide" is not defined. See issue #6.
 
### 4.7 Outcome: `AEOUT`
 
| AEOUT | CDISC code | Athena description | observation_concept_id |
|---|---|---|---|
| `FATAL` | C48275 (VERIFY) | Adverse incident resulting in death | `4236718` (VERIFY) |
| `NOT RECOVERED/NOT RESOLVED` | C49494 | Not recovered from adverse event | `4221564` |
| `RECOVERED/RESOLVED WITH SEQUELAE` | C49495 | Recovered from adverse event with sequelae | `1074130` (VERIFY) |
| `RECOVERED/RESOLVED` | C49498 (VERIFY) | Complete recovery from adverse event | `1447896` (VERIFY) |
| `RECOVERING/RESOLVING` | C49496 | Recovering from adverse event | `1074213` (VERIFY) |
| `UNKNOWN` | C17998 | n/a | **Do not emit** |
 
When `AEOUT = FATAL`, also write a `DEATH` record (§5 step 8).
 
### 4.8 `observation_date` for AE rows *(CHANGED: source applied dates inconsistently; rule added)*
 
| Row | observation_date |
|---|---|
| `441207` flag and drug rows | AE start date |
| Seriousness, severity, grade, causality | AE start date |
| Outcome (`AEOUT`) | AE end date if present, otherwise AE start date |
 
---
 
## 5. Record generation algorithm (per `ae` row)
 
```text
INPUT: one SDTM ae row (USUBJID, AETERM, AEDECOD, AESTDY/AESTDTC, AEENDY/AEENDTC,
       AESER, AESEV, AETOXGR, AEREL, AERELNST, AEOUT, AEHOSP, AEDTH)
       + subject's ex, cm, lb, sv, ds, relrec rows
       + study reference date (study day 1)
 
1. Resolve dates (§6).
2. CONDITION_OCCURRENCE  → C
     (CHANGED: if the mapped concept is in the Observation domain, write an OBSERVATION
      record O instead, with observation_source_value = 'AETERM=' || AETERM, and link
      steps 3 and 5 to O with field 1147165. Unmapped AEs → condition_concept_id = 0.)
     condition_concept_id      = map(AETERM, AEDECOD)
     condition_start_date      = date(AESTDY | AESTDTC)
     condition_end_date        = date(AEENDY | AEENDTC)     -- null if ongoing
     condition_type_concept_id = 32809
     condition_source_value    = 'AETERM=' || AETERM
3. OBSERVATION 441207 flag → linked to C (1147127), source_value = 'DOMAIN AE'
   (every AE, once per AE)
4. Determine suspected drugs (INTERIM, §4.1):
     - study drug, if AEREL is populated and != 'NOT RELATED'
     - non-study drug(s) named in AERELNST / AERELNSP
   If none: skip to step 5.
   For each suspected drug, pick ONE exposure D = closest exposure starting on/before
   AE onset (INTERIM, §3.4).
   OBSERVATION 441207 → linked to D (1147094),
     source_value = 'EXTRT=<x>' (study drug) or 'CMTRT=<x>' / AERELNST text (con-med)
5. For each populated modifier, one OBSERVATION linked to C (1147127):
     AESER=Y  → 4158959 serious reportable event  (skip N/blank)
     AESEV    → §4.3
     AETOXGR  → §4.4 (CTCAE only)
     AEREL    → §4.5 custom concept
     AERELNST → §4.6 custom concept
     AEOUT    → §4.7                               (skip UNKNOWN)
   observation_source_value = '<VAR>=<value>'
   observation_date per §4.8
6. For supporting lab results (lb) used to diagnose/grade the AE:
     MEASUREMENT linked to C (measurement_event_id=C, meas_event_field_concept_id=1147127)
7. If AEHOSP = Y: VISIT_OCCURRENCE visit_concept_id=8717 (inpatient hospital),
     visit_source_value='AEHOSP=Y'
8. If AEOUT = FATAL or AEDTH = Y: DEATH
     death_date = AE end date / DS date, cause_concept_id = condition_concept_id,
     cause_source_value = 'AETERM=' || AETERM
9. Optionally set visit_occurrence_id on the records above (supplementary only, §3.3).
```
 
 
---
 
## 6. Dates: study day → calendar date
 
SDTM often gives only study-day numbers (`--STDY`, `--ENDY`). OHDSI Clinical Trials WG convention:
 
1. Choose a **reference date** for study day 1. Example: the first-patient-enrolled date from the trial's publication. Per-subject reference dates are also used in the examples.
2. **Document that choice in the metadata table.**
3. Calculate the date as `date = reference_date + (study_day − 1)`. There is no study day 0 in SDTM, so for negative study days use `date = reference_date + study_day` (day −1 is the day before day 1). *(CHANGED: negative-day rule added)*
Example: if day 1 = 2018-02-12, day 10 = 2018-02-21.
 
Write all dates as ISO `YYYY-MM-DD`.
 
---
 
## 7. Worked examples
 
These come from the proposal. IDs are illustrative. `*` marks a required CDM field. Where the source has a known inconsistency, an inline `# NOTE` calls it out.
 
### Example 1: Cough, possibly related to lisinopril (non-serious)
 
**SDTM**
 
| Domain | Row |
|---|---|
| `ex` | USUBJID=1, EXTRT=Lisinopril, EXCAT=Investigational Product, EXDOSE=20, EXDOSU=mg, EXFORM=Tablet, EXROUTE=Oral, EXSTDY=1, EXENDY=10 |
| `ae` | USUBJID=1, AETERM=Cough, AESEV=Mild, AESER=N, AEREL=Possibly related, AEOUT=Recovered/Resolved, AESTDY=10, AEENDY=12 |
 
Reference date: day 1 = 2018-02-12.
 
```yaml
drug_exposure:
  - {drug_exposure_id: 678, person_id: 1, drug_concept_id: 19080129,  # lisinopril 20 mg oral tablet
     drug_exposure_start_date: 2018-02-12, drug_exposure_end_date: 2018-02-21,
     drug_type_concept_id: 32809, days_supply: 10, route_concept_id: 4132161,  # oral
     drug_source_value: "EXTRT=lisinopril", route_source_value: "EXROUTE=oral",
     dose_unit_source_value: "EXDOSU=mg"}
 
condition_occurrence:
  - {condition_occurrence_id: 4321, person_id: 1, condition_concept_id: 254761,  # Cough
     condition_start_date: 2018-02-21, condition_end_date: 2018-02-23,
     condition_type_concept_id: 32809, condition_source_value: "AETERM=cough"}
 
observation:
  - {observation_id: 8641, observation_concept_id: 441207, observation_date: 2018-02-21,
     visit_occurrence_id: 117, observation_source_value: "DOMAIN AE",
     observation_event_id: 4321, obs_event_field_concept_id: 1147127}
  - {observation_id: 8642, observation_concept_id: 441207, observation_date: 2018-02-21,
     observation_source_value: "EXTRT=lisinopril",
     observation_event_id: 678, obs_event_field_concept_id: 1147094}       # → drug (only lisinopril exposure before onset)
  - {observation_id: 8643, observation_concept_id: CUSTOM_CAUSALITY_POSSIBLY_RELATED,
     observation_date: 2018-02-21,  # CHANGED: was 2018-02-23; onset date per §4.8
     observation_source_value: "AEREL=Possibly related",
     observation_event_id: 4321, obs_event_field_concept_id: 1147127}
  - {observation_id: 8644, observation_concept_id: 4116992, observation_date: 2018-02-21,  # mild — CHANGED: was 2018-02-23; onset date per §4.8
     observation_source_value: "AESEV=mild",
     observation_event_id: 4321, obs_event_field_concept_id: 1147127}
  - {observation_id: 8646, observation_concept_id: 1447896, observation_date: 2018-02-23,  # complete recovery — CHANGED: source format 2/23/2018 → ISO; end date per §4.8
     observation_source_value: "AEOUT=resolved",
     observation_event_id: 4321, obs_event_field_concept_id: 1147127}
# All observation rows: person_id=1, observation_type_concept_id=32809.
# AESER=N → no seriousness row.
```
 
### Example 2: Neutropenia, CTCAE Grade 3, serious (hospitalized), probably related to docetaxel
 
Docetaxel 10 mg/mL IV at 100 mg/m² × BSA 1.6 m² = 160 mg on day 1. Neutropenia on day 8 (ANC 0.8 × 10⁹/L is Grade 3 under CTCAE v5). One-day hospitalization. Day 1 = 2022-10-22.
 
**SDTM**
 
| Domain | Row |
|---|---|
| `ex` | USUBJID=2, EXTRT=docetaxel, EXDOSE=160, EXDOSU=mg, EXFORM=IV solution, EXROUTE=Intravenous, EXSTDY=1, EXENDY=1 |
| `lb` | USUBJID=2, LBTEST=Neutrophils, LBCAT=Hematology, LBSPEC=Blood, LBORRES=0.8, LBORRESU=10^9/L, LBNRIND=low, LBSTNRLO=1.5, LBSTNRHI=7.0, EPOCH=TREATMENT, LBDY=8 *(CHANGED: source column names LBRIND / LBSTRHI corrected to SDTM LBNRIND / LBSTNRHI)* |
| `ae` | USUBJID=2, AETERM=Neutropenia, AETOXGR=3, AESER=Y, AEHOSP=Y, AEREL=probably related, AEOUT=Not recovered, AESTDY=8, AEENDY=(blank) |
 
```yaml
drug_exposure:
  - {drug_exposure_id: 931, person_id: 2, drug_concept_id: 1315942,  # docetaxel
     drug_exposure_start_date: 2022-10-22, drug_exposure_end_date: 2022-10-22,
     drug_type_concept_id: 32809, quantity: 1, route_concept_id: 35807199,  # intravenous
     drug_source_value: "EXTRT=docetaxel", route_source_value: "EXROUTE=IV solution",
     dose_unit_source_value: "EXDOSE+EXDOSU=160 mg"}
 
condition_occurrence:
  - {condition_occurrence_id: 5432, person_id: 2, condition_concept_id: 320073,  # Neutropenia
     condition_start_date: 2022-10-29, condition_type_concept_id: 32809,
     condition_source_value: "AETERM=Neutropenia"}
 
measurement:
  - {measurement_id: 12546, person_id: 2,
     measurement_concept_id: 3013650,   # Neutrophils [#/volume] in Blood by Automated count
     measurement_date: 2022-10-29, measurement_type_concept_id: 32809,
     value_as_number: 0.8, value_as_concept_id: 4267416,  # low
     unit_source_value: "10^9/L", unit_source_concept_id: 9444,  # billion per liter (VERIFY)
     range_low: 1.5, range_high: 7.0, measurement_source_value: "0.8 x 10^9/L",
     measurement_event_id: 5432, meas_event_field_concept_id: 1147127}
 
observation:   # person_id=2, observation_type_concept_id=32809
  - {observation_id: 76543, observation_concept_id: 441207, observation_date: 2022-10-29,
     observation_source_value: "DOMAIN AE", observation_event_id: 5432, obs_event_field_concept_id: 1147127}
  - {observation_id: 76544, observation_concept_id: 441207, observation_date: 2022-10-29,
     observation_source_value: "EXTRT=docetaxel", observation_event_id: 931, obs_event_field_concept_id: 1147094}  # CHANGED: source_value was "DOMAIN AE"; aligned with Example 1 drug-row pattern
  - {observation_id: 76545, observation_concept_id: CUSTOM_CAUSALITY_PROBABLY_RELATED, observation_date: 2022-10-29,
     observation_source_value: "AEREL=probably related", observation_event_id: 5432, obs_event_field_concept_id: 1147127}
  - {observation_id: 76546, observation_concept_id: 763791, observation_date: 2022-10-29,   # CTCAE Grade 3
     observation_source_value: "AETOXGR=3", observation_event_id: 5432, obs_event_field_concept_id: 1147127}
  - {observation_id: 76547, observation_concept_id: 4158959, observation_date: 2022-10-29,  # serious reportable event
     observation_source_value: "AESER=Y", observation_event_id: 5432, obs_event_field_concept_id: 1147127}
  - {observation_id: 76549, observation_concept_id: 4221564, observation_date: 2022-10-29,  # not recovered — CHANGED: was 2022-10-30; no AE end date, so onset date per §4.8
     observation_source_value: "AEOUT=Not recovered", observation_event_id: 5432, obs_event_field_concept_id: 1147127}
 
visit_occurrence:
  - {visit_occurrence_id: 6648, person_id: 2, visit_concept_id: 8717,  # inpatient hospital
     visit_start_date: 2022-10-29, visit_end_date: 2022-10-30,
     visit_type_concept_id: 32809, visit_source_value: "AEHOSP=Y"}
```
 
### Example 3: Abdominal cramps attributed to a concomitant medication (loperamide), not the study drug
 
PA-824 (later named pretomanid) 200 mg oral daily for 8 weeks. Day 1 = 2018-05-10. Diarrhea on day 39 (attributed to contaminated water) was treated with loperamide: a 4 mg loading dose (2 × 2 mg) on day 39, then 2 mg daily on days 40–42. Moderate abdominal cramps began on day 41, judged likely related to loperamide and not related to the study drug. Still resolving when recorded.
 
**SDTM**
 
| Domain | Row |
|---|---|
| `ex` | USUBJID=3, EXTRT=PA-824, EXDOSE=200, EXDOSU=mg, EXFORM=tablet, EXROUTE=oral, EXSTDY=1, EXENDY=57 *(CHANGED: EXFORM "table" → "tablet")* |
| `cm` | USUBJID=3, CMSEQ=5, CMTRT=loperamide, CMDOSE=2 *(CHANGED: column CMOSE → CMDOSE)*, CMDOSU=mg, CMFORM=tablet, CMROUTE=oral, CMDOSFRQ=bid, CMSTDY=39, CMENDY=39 |
| `cm` | USUBJID=3, CMSEQ=6, CMTRT=loperamide, CMDOSE=2, CMDOSU=mg, CMFORM=tablet, CMROUTE=oral, CMDOSFRQ=qd, CMSTDY=40, CMENDY=42 |
| `ae` | USUBJID=3, AETERM=Abdominal Cramps, AESEV=Moderate, AESER=(blank), AEHOSP=N, AEREL=not related, AERELNST=Likely related to loperamide, AEOUT=Resolving, AESTDY=41 |
 
```yaml
drug_exposure:
  - {drug_exposure_id: 656, person_id: 3, drug_concept_id: 37496487,  # pretomanid 200 mg oral tablet
     drug_exposure_start_date: 2018-05-10, drug_exposure_end_date: 2018-07-05,
     drug_type_concept_id: 32809, quantity: 1, days_supply: 57,  # CHANGED: was 56; days 1–57 inclusive = 57
     sig: "4041300 (once daily)", route_concept_id: 4132161,
     drug_source_value: "EXTRT=PA-824", route_source_value: "EXROUTE=oral",
     dose_unit_source_value: "EXDOSE+EXDOSU=200 mg"}
  - {drug_exposure_id: 1647, person_id: 3, drug_concept_id: 991879,  # loperamide HCl 2 mg oral tablet
     drug_exposure_start_date: 2018-06-17, drug_exposure_end_date: 2018-06-17,
     drug_type_concept_id: 32809, quantity: 2, days_supply: 1, sig: "4044571 (twice a day)",
     route_concept_id: 4132161, drug_source_value: "CMTRT=loperamide",
     route_source_value: "CMFORM=tablet", dose_unit_source_value: "CMDOSE+CMDOSU=2 mg"}
  - {drug_exposure_id: 1648, person_id: 3, drug_concept_id: 991879,
     drug_exposure_start_date: 2018-06-18, drug_exposure_end_date: 2018-06-20,
     drug_type_concept_id: 32809, quantity: 1, days_supply: 3, sig: "4041300 (once daily)",
     route_concept_id: 4132161, drug_source_value: "CMTRT=loperamide",
     route_source_value: "CMFORM=tablet", dose_unit_source_value: "CMDOSE+CMDOSU=2 mg"}
 
condition_occurrence:
  - {condition_occurrence_id: 761, person_id: 3, condition_concept_id: 4196986,  # Stomach cramps
     condition_start_date: 2018-06-19, condition_type_concept_id: 32809,
     condition_source_value: "AETERM=Abdominal Cramps"}
 
observation:   # person_id=3, observation_type_concept_id=32809
  - {observation_id: 94314, observation_concept_id: 441207, observation_date: 2018-06-19,
     observation_source_value: "DOMAIN AE",  # CHANGED: source also appended AERELNST text here; kept on drug/causality rows only
     observation_event_id: 761, obs_event_field_concept_id: 1147127}
  - {observation_id: 94315, observation_concept_id: 441207, observation_date: 2018-06-19,
     observation_source_value: "AERELNST=likely related to non-study drug",
     observation_event_id: 1648, obs_event_field_concept_id: 1147094}   # CHANGED: source field name drug_occurrence_id → drug_exposure_id. 1648 = closest loperamide exposure before onset (INTERIM §3.4)
  - {observation_id: 94316, observation_concept_id: CUSTOM_CAUSALITY_LIKELY_RELATED,  # NOTE: issue #6
     observation_date: 2018-06-19,
     observation_source_value: "AERELNST=likely related to non-study drug",
     observation_event_id: 761, obs_event_field_concept_id: 1147127}
  - {observation_id: 94317, observation_concept_id: 4285732, observation_date: 2018-06-19,  # moderate
     observation_source_value: "AESEV=moderate",
     observation_event_id: 761, obs_event_field_concept_id: 1147127}
  - {observation_id: 94319, observation_concept_id: 1074213, observation_date: 2018-06-19,  # recovering
     observation_source_value: "AEOUT=resolving",
     observation_event_id: 761, obs_event_field_concept_id: 1147127}
# Flag row 94314 present (every AE). No 441207 drug row for PA-824: AEREL=not related (INTERIM §4.1).
# AEREL=not related causality row for the study drug is not emitted in the source; see issue #8.
# CHANGED: source row 17A was missing observation_type_concept_id; 32809 applied to all rows.
```
 
### Example 4: Fatal SAE (heart failure) not related to study drug, with early withdrawal
 
The `ds` record documents that participation ended because of death. `relrec` links the DS and AE records (`RELID=1`).
 
**SDTM**
 
| Domain | Row |
|---|---|
| `ds` | USUBJID=123102, DSSEQ=5, DSTERM=Heart Failure, DSDECOD=DEATH, DSCAT=DISPOSITION EVENT, EPOCH=TREATMENT, DSDTC=2003-09-29, DSSTDTC=2003-09-29 |
| `ae` | USUBJID=123102, AESEQ=7, AETERM=Heart Failure, AESTDTC=2003-09-29, AEENDTC=2003-09-29, AESEV=SEVERE, AESER=Y, AEREL=NOT RELATED, AEOUT=FATAL, AESOC=CARDIOVASCULAR SYSTEM, AEDTH=Y |
| `sv` | VISITNUM=2 "DAY 1" (SVSTDY=1); VISITNUM=6 "EARLY WITHDRAWAL" (SVSTDY=15) |
| `relrec` | (DS, DSSEQ=5, RELID=1), (AE, AESEQ=7, RELID=1), RELTYPE=ONE |
 
```yaml
visit_occurrence:
  - {visit_occurrence_id: 123102501, person_id: 123102,
     visit_concept_id: 42528936,  # Trial Early Withdrawal Date (VERIFY)
     visit_start_date: 2003-09-29, visit_end_date: 2003-09-29,  # CHANGED: source said 2023-09-29 (typo)
     visit_type_concept_id: 32809, visit_source_value: "SV.VISIT=Early Withdrawal"}
 
condition_occurrence:
  - {condition_occurrence_id: 354, person_id: 123102, condition_concept_id: 316139,  # cardiac failure
     condition_start_date: 2003-09-29, condition_type_concept_id: 32809,
     condition_source_value: "AETERM=Heart Failure"}
 
observation:   # person_id=123102, observation_type_concept_id=32809, all linked to 354 / 1147127
  - {observation_id: 3200, observation_concept_id: 441207, observation_source_value: "DOMAIN AE"}  # CHANGED: flag row added; source omitted it (every AE gets one, §4.1)
  - {observation_id: 3201, observation_concept_id: 4158959, observation_source_value: "AESER=Y"}  # serious reportable event
  - {observation_id: 3202, observation_concept_id: CUSTOM_CAUSALITY_NOT_RELATED, observation_source_value: "AEREL=not related"}
  - {observation_id: 3203, observation_concept_id: 4087703, observation_source_value: "AESEV=severe"}
  - {observation_id: 3204, observation_concept_id: 4236718, observation_source_value: "AEOUT=fatal"}
  # all observation_date: 2003-09-29
  # No 441207 drug row: AEREL=NOT RELATED and no non-study drug implicated (INTERIM §4.1)
 
death:
  - {person_id: 123102, death_date: 2003-09-29, death_type_concept_id: 32809,
     cause_concept_id: 316139, cause_source_value: "AETERM=heart failure"}
```
 
---
 
## 8. Validation checks to implement
 
- [ ] Every CONDITION_OCCURRENCE derived from `ae` has exactly one `441207` flag OBSERVATION linked by `(observation_event_id, 1147127)`.
- [ ] AEs with `AEREL = NOT RELATED` and no non-study drug implicated have no `441207` drug row. *(INTERIM)*
- [ ] Each suspected drug of an AE has exactly one `441207` drug row, pointing at an exposure with `drug_exposure_start_date <= condition_start_date`. *(INTERIM)*
- [ ] Every OBSERVATION/MEASUREMENT with `*_event_field_concept_id = 1147127` resolves to an existing `condition_occurrence_id` for the **same `person_id`**.
- [ ] Every OBSERVATION with `obs_event_field_concept_id = 1147094` resolves to an existing `drug_exposure_id` for the same `person_id`.
- [ ] No OBSERVATION rows for `AESER IN ('N', '')` or `AEOUT = 'UNKNOWN'`.
- [ ] At most one row per modifier type (seriousness / severity / grade / causality / outcome) per AE condition.
- [ ] `AETOXGR` rows exist only when the define.xml grading scale is CTCAE.
- [ ] `AEOUT = FATAL` ⇒ a DEATH row exists; `AEHOSP = Y` ⇒ an inpatient VISIT_OCCURRENCE exists.
- [ ] All hard-coded concept IDs exist, are standard and valid in the loaded vocabulary version. Custom causality concepts are `>= 2000000000`.
- [ ] The study reference date is recorded in the metadata table, and every derived date matches `ref + (day − 1)`.
---
 
## 9. Open issues — do not guess
 
Unresolved problems in the source proposal. An agent hitting any of these should **stop and flag** rather than pick a value.
 
| # | Issue | Detail |
|---|---|---|
| 1 | ~~Serious reportable event ID~~ | **Resolved:** `4158959`. |
| 2 | Causality concepts are `TBD` | Standard concepts will be requested from the OHDSI Vocabulary Team. Use project custom concepts meanwhile. |
| 3 | CDISC code overlaps | Grade 1 reuses `C41338` (Mild). Grade 5 and FATAL both use `C48275`. Several IDs are highlighted as unconfirmed in the source. (Grade 2 typo fixed.) |
| 4 | **INTERIM:** drug rows for drug-related AEs only; `441207` as the flag for unrelated AEs | Awaiting the author. (a) Confirm drug rows only for drug-related AEs. (b) Is `441207` (*adverse reaction to drug*) acceptable as the flag for AEs judged not related to any drug, or should a more neutral "adverse event" concept be used? (c) Should `UNLIKELY RELATED` count as drug-related (currently yes)? |
| 5 | **INTERIM:** closest prior exposure | Awaiting the author. Alternatives were: all exposures before onset, or all exposures of the suspected drug. |
| 6 | "Likely related" is not a CDISC AEREL term | Example 3 uses "likely related" from free-text `AERELNST`. No mapping exists from free-text AERELNST/AERELNSP to the causality scale. |
| 7 | ~~Date typo in Example 4~~ | **Fixed** (2023 → 2003). |
| 8 | Study-drug causality row when `AEREL = NOT RELATED` | Should a "Causality – Not related" row be emitted? Example 4 does; Example 3 does not. Current algorithm emits it whenever AEREL is populated (consistent with Example 4); Example 3 left as in source. |
| 9 | ~~Field concept IDs~~ | **Resolved:** the source's `1147663` / `1147707` are CDM v6.0 field concepts. Replaced with the CDM v5.4 field concepts `1147127` / `1147094`, and added `1147165` for observation_id. |
 
---
 
## 10. Changelog vs source document
 
| Location | Change |
|---|---|
| Throughout | OBSERVATION_OCCURRENCE / `observation_occurrence_id` → CDM v5.4 `OBSERVATION` / `observation_id` |
| §3.1, §4.2, Ex 2, Ex 4 | Serious reportable event set to `4158959` (source had three conflicting IDs) |
| §4.1, §5, §8 | `441207` flag row for every AE; **INTERIM:** `441207` drug row only for drug-related AEs |
| Ex 4 | Added missing `441207` flag row (3200) |
| §3.4, §5, §8 | **INTERIM:** drug row links the closest exposure before AE onset |
| §4.2 | Non-serious inference no longer depends on `441207` presence |
| §4.4 | CTCAE Grade 2 CDISC code C41389 → C41339 |
| §4.8 | Added `observation_date` rule; Ex 1 causality/severity 02-23 → 02-21; Ex 2 outcome 10-30 → 10-29 |
| Ex 1 | Outcome date `2/23/2018` → ISO `2018-02-23` |
| Ex 2 | SDTM column names LBRIND/LBSTRHI → LBNRIND/LBSTNRHI; drug-row source_value "DOMAIN AE" → "EXTRT=docetaxel" |
| Ex 3 | EXFORM "table" → "tablet"; CMOSE → CMDOSE; PA-824 days_supply 56 → 57; field name drug_occurrence_id → drug_exposure_id; missing observation_type_concept_id added; AERELNST text removed from AE flag row |
| Ex 4 | VISIT_OCCURRENCE year 2023 → 2003 |
| §0, §2, §3.2, §4, §5 | AE event record goes to the domain of its mapped concept (CONDITION_OCCURRENCE or OBSERVATION) instead of always CONDITION_OCCURRENCE; unmapped AEs → CONDITION_OCCURRENCE with concept `0` |
| Throughout | Field concepts `1147663` → `1147127` and `1147707` → `1147094` (CDM v6.0 → v5.4); added `1147165` (observation_id) |
| §6 | Added negative study day rule (no day 0) |
 
---

## 11. Project implementation notes (TB-1015)

Decisions made when applying this convention to the TB-1015 dataset. They are interpretations of the `INTERIM` rules in §3.4 and §4.1, not changes to the convention.

| Topic | Decision | Rationale |
|---|---|---|
| Suspected study drugs | `AEREL` is treated as relating to the **whole study regimen**. For a drug-related AE, every study drug ingredient the subject received in `ex` is a suspected drug. | The per-drug relatedness columns (`AERELBDQ`, `AERELPMD`, `PZASUSAE`, etc.) are empty for every AE, so `AEREL` is the only signal. |
| Exposures eligible for study drug rows | Only `DRUG_EXPOSURE` records derived from `ex`. A `cm` record with the same ingredient is not linked as the study drug. | A study drug row should point at a study drug administration. |
| Vitamin B6 | Included as a suspected study drug. | `ex` records it with `EXCAT = INVESTIGATIONAL PRODUCT` (control arm regimen). |
| `ex` concept mapping | `EXTRT` is mapped to the RxNorm **ingredient** (`source_vocabulary_id = 'TB1015_EX'` in `source_to_concept_map`). PA-824 → pretomanid, VITAMIN B6 → pyridoxine. | `ex` records only the daily total dose per drug, and the control arm's fixed-dose combination tablets are split into one row per component. |
| `ex` granularity | One `DRUG_EXPOSURE` per `ex` row (one row per dose day). | Matches the source. The "closest exposure before onset" (§3.4) is therefore the most recent dose day on or before onset. |
| Missing prior exposure | Related AEs with no `ex` exposure on or before onset (including AEs with no start day) get no drug row. They are reported by the warning test `ae_related_without_prior_exposure`. | §3.4: emit no drug row and log a warning. |
