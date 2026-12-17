# 07_reconcile_evidence.R
# Evidence for reconciling ambiguous NTEE codes, using within-org history.
#
# Ambiguous kinds (see output/nteev2_edge_case_rules.md):
#   spec4     4-char specialty code, digits 2-3 in 01-19        (B117, I036)   rule B1
#   invalid3  3-char not in NCCS lookup                         (P72, P2C)     rule B3
#   invalid4  4-char whose first 3 are not in the lookup        (B71Z, T00Z)   rule B4
#   undef3    3-char undefined common code 04,06-10,13-18       (B04, S10)     rule B7
#   stub      1-2 chars                                         (X2, P0)       rule B5
#   nonalpha  first char not a letter                           (052)          rule B10
#
# Evidence ladder for one (EIN, vintage, raw code):
#   E1 same-row NTEEFINAL (legacy)          E2 NTEEFINAL for same EIN, other legacy vintages
#   E3 IRS NTEE_CD for same EIN (2023+)     E4 valid legacy NTEECC for same EIN, other vintages
#   E5 padded code validated against lookup  (spec4 only)
# Writes output/27_* tables and DB tables rc_obs, rc_cases.
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output")
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
on.exit(dbDisconnect(con, shutdown = TRUE))
dbExecute(con, sprintf("SET temp_directory='%s'", file.path(ROOT, "tmp"))); dbExecute(con, "SET memory_limit='24GB'")
run <- function(name, sql) {
  d <- dbGetQuery(con, sql); write.csv(d, file.path(OUT, paste0(name, ".csv")), row.names = FALSE, na = "")
  cat(sprintf("\n## %s (%d rows)\n", name, nrow(d))); print(utils::head(d, 40), row.names = FALSE); invisible(d)
}

dbExecute(con, "CREATE OR REPLACE TABLE ref_ntee_lookup AS
  SELECT ntee_code, ntee_code_definition FROM read_csv('D:/BMF_NTEE_AUDIT/reference/lookups/ntee_code.csv', all_varchar=true)")
dbExecute(con, "
CREATE OR REPLACE MACRO ntee_valid(c) AS (c IN (SELECT ntee_code FROM ref_ntee_lookup));
CREATE OR REPLACE MACRO d23(c) AS TRY_CAST(substr(c, 2, 2) AS INTEGER);
CREATE OR REPLACE MACRO is_spec(c) AS (regexp_matches(coalesce(c,''), '^[A-Z][0-9]{2}') AND d23(c) BETWEEN 1 AND 19);
CREATE OR REPLACE MACRO ntee_kind(c) AS (CASE
  WHEN c IS NULL THEN 'missing'
  WHEN NOT regexp_matches(c, '^[A-Z]') THEN 'nonalpha'
  WHEN length(c) <= 2 THEN 'stub'
  WHEN length(c) = 3 AND ntee_valid(c) THEN 'valid3'
  WHEN length(c) = 3 AND is_spec(c) THEN 'undef3'
  WHEN length(c) = 3 THEN 'invalid3'
  WHEN length(c) = 4 AND is_spec(c) THEN 'spec4'
  WHEN length(c) = 4 AND ntee_valid(substr(c,1,3)) THEN 'valid3mod'
  WHEN length(c) = 4 THEN 'invalid4'
  WHEN length(c) = 5 THEN 'five'
  ELSE 'other' END);
-- field code a specialty code points at: 5-char -> letter+pos4-5 ; 4-char -> letter+pos4+'0'
CREATE OR REPLACE MACRO spec_field(c) AS (CASE
  WHEN length(c) = 5 AND is_spec(c) THEN substr(c,1,1) || substr(c,4,2)
  WHEN length(c) = 4 AND is_spec(c) THEN substr(c,1,1) || substr(c,4,1) || '0'
  WHEN length(c) = 5 THEN substr(c,1,3) END);
-- comparable 'field' for any code: specialty -> field it points at (NULL if none), else first 3
CREATE OR REPLACE MACRO any_field(c) AS (CASE
  WHEN c IS NULL THEN NULL
  WHEN is_spec(c) AND length(c) >= 4 THEN spec_field(c)
  WHEN is_spec(c) THEN NULL
  ELSE substr(c,1,3) END);
")

have <- function(t) nrow(dbGetQuery(con, sprintf("SELECT 1 FROM information_schema.tables WHERE table_name='%s'", t))) > 0
REBUILD <- isTRUE(as.logical(Sys.getenv('REBUILD', 'FALSE')))
# ---- observations: one row per (EIN, vintage, source) with raw + std codes --------
if (REBUILD || !have("rc_obs")) dbExecute(con, "
CREATE OR REPLACE TABLE rc_obs AS
SELECT ein2, vintage_ym, family, source_id,
       CASE WHEN family = 'raw_irs_monthly' THEN 'irs' ELSE 'legacy' END src,
       CASE WHEN family = 'raw_irs_monthly' THEN ntee_irs ELSE ntee_nccs_cc END code,
       CASE WHEN family = 'raw_irs_monthly' THEN ntee_irs_orig ELSE ntee_nccs_cc_orig END code_orig,
       CASE WHEN family = 'raw_nccs_legacy' THEN ntee_nccs_final END final,
       CASE WHEN family = 'raw_nccs_legacy' THEN ntee_nccs_final_orig END final_orig
FROM bmf_long
WHERE family IN ('raw_nccs_legacy', 'raw_irs_monthly') AND ein2 IS NOT NULL
  AND source_id IN (SELECT source_id FROM sources WHERE duplicate_of IS NULL)")
if (!"kind" %in% dbListFields(con, "rc_obs")) { dbExecute(con, "ALTER TABLE rc_obs ADD COLUMN kind VARCHAR"); dbExecute(con, "UPDATE rc_obs SET kind = ntee_kind(code)") }

run("27a_kind_by_source", "
SELECT src, kind, count(*) n_rows, count(DISTINCT ein2) n_eins, count(DISTINCT code) n_codes, any_value(code_orig) example
FROM rc_obs GROUP BY ALL ORDER BY src, n_rows DESC")

# ---- E1: same-row NTEEFINAL vs padding (spec4 in legacy) --------------------------
run("27b_spec4_same_row_final", "
SELECT length(final) len_final, ntee_kind(final) final_kind,
  count(*) n,
  round(100*avg((final LIKE code || '%')::INT),2) pct_final_extends_cc,
  round(100*avg((spec_field(final) = spec_field(code))::INT),2) pct_padguess_exact,
  round(100*avg((ntee_valid(spec_field(final)))::INT),2) pct_final_field_valid,
  round(100*avg((ntee_valid(spec_field(code)))::INT),2) pct_padguess_valid
FROM rc_obs WHERE src='legacy' AND kind='spec4' GROUP BY ALL ORDER BY n DESC")

# ---- per-EIN evidence ----------------------------------------------------------------
if (REBUILD || !have("rc_ein_evidence")) dbExecute(con, "
CREATE OR REPLACE TABLE rc_ein_evidence AS
SELECT ein2,
  -- E2: modal NTEEFINAL-derived field across legacy vintages (5-char finals only)
  mode(spec_field(final)) FILTER (WHERE length(final)=5) e2_final_field,
  count(DISTINCT spec_field(final)) FILTER (WHERE length(final)=5) e2_n_distinct,
  -- E3: IRS-era codes (valid 3-char, and spec4 4-char)
  mode(code) FILTER (WHERE src='irs' AND kind IN ('valid3','valid3mod')) e3_irs_code_mode,
  mode(any_field(code)) FILTER (WHERE src='irs' AND kind IN ('valid3','valid3mod','spec4')) e3_irs_field_mode,
  max(vintage_ym) FILTER (WHERE src='irs' AND kind IN ('valid3','valid3mod')) e3_irs_last,
  -- E4: valid legacy NTEECC
  mode(code) FILTER (WHERE src='legacy' AND kind IN ('valid3','valid3mod')) e4_legacy_valid_mode,
  bool_or(kind NOT IN ('valid3','valid3mod','missing')) any_ambiguous
FROM rc_obs GROUP BY ein2")

# ---- cases: distinct (EIN, src, raw code) for ambiguous kinds -----------------------
dbExecute(con, "
CREATE OR REPLACE TABLE rc_cases AS
SELECT o.ein2, o.src, o.kind, o.code, any_value(o.code_orig) code_orig,
  count(*) n_vintages, min(o.vintage_ym) first_vintage, max(o.vintage_ym) last_vintage,
  mode(spec_field(o.final)) FILTER (WHERE length(o.final)=5) e1_final_field,
  e.e2_final_field, e.e2_n_distinct, e.e3_irs_code_mode, e.e3_irs_field_mode, e.e4_legacy_valid_mode,
  CASE WHEN o.kind='spec4' AND ntee_valid(spec_field(o.code)) THEN spec_field(o.code) END e5_padded
FROM rc_obs o JOIN rc_ein_evidence e USING (ein2)
WHERE o.kind IN ('spec4','invalid3','invalid4','undef3','stub','nonalpha')
GROUP BY o.ein2, o.src, o.kind, o.code, e.e2_final_field, e.e2_n_distinct, e.e3_irs_code_mode, e.e3_irs_field_mode, e.e4_legacy_valid_mode")

# resolution by ladder
dbExecute(con, "ALTER TABLE rc_cases ADD COLUMN resolved VARCHAR; ALTER TABLE rc_cases ADD COLUMN res_method VARCHAR;")
dbExecute(con, "
UPDATE rc_cases SET resolved = r.resolved, res_method = r.res_method FROM (
  SELECT ein2, src, code,
    CASE WHEN kind='spec4' THEN coalesce(
           CASE WHEN ntee_valid(e1_final_field) THEN e1_final_field END,
           CASE WHEN ntee_valid(e2_final_field) AND substr(e2_final_field,1,2) = substr(e5_padded,1,2) THEN e2_final_field END,
           CASE WHEN substr(e3_irs_code_mode,1,2) = substr(spec_field(code),1,2) THEN e3_irs_code_mode END,
           e5_padded)
         ELSE coalesce(e2_final_field, e3_irs_code_mode, e4_legacy_valid_mode) END resolved,
    CASE WHEN kind='spec4' THEN
           CASE WHEN ntee_valid(e1_final_field) THEN 'E1 same-row NTEEFINAL'
                WHEN ntee_valid(e2_final_field) AND substr(e2_final_field,1,2) = substr(e5_padded,1,2) THEN 'E2 NTEEFINAL other vintage'
                WHEN substr(e3_irs_code_mode,1,2) = substr(spec_field(code),1,2) THEN 'E3 IRS code same EIN'
                WHEN e5_padded IS NOT NULL THEN 'E5 padded + valid'
                ELSE 'unresolved' END
         ELSE CASE WHEN e2_final_field IS NOT NULL THEN 'E2 NTEEFINAL other vintage'
                   WHEN e3_irs_code_mode IS NOT NULL THEN 'E3 IRS code same EIN'
                   WHEN e4_legacy_valid_mode IS NOT NULL THEN 'E4 valid legacy code same EIN'
                   ELSE 'unresolved' END END res_method
  FROM rc_cases) r
WHERE rc_cases.ein2 = r.ein2 AND rc_cases.src = r.src AND rc_cases.code = r.code")

run("27c_resolution_by_kind", "
SELECT src, kind, res_method, count(*) n_cases, sum(n_vintages) n_rows,
  round(100*count(*)/sum(count(*)) OVER (PARTITION BY src, kind),1) pct_of_kind
FROM rc_cases GROUP BY src, kind, res_method ORDER BY src, kind, n_cases DESC")

# ---- agreement between independent evidence (does the error persist / agree?) --------
run("27d_spec4_evidence_agreement", "
SELECT src,
  count(*) FILTER (WHERE e1_final_field IS NOT NULL AND e3_irs_field_mode IS NOT NULL) n_final_and_irs,
  round(100*avg((e1_final_field = e3_irs_field_mode)::INT) FILTER (WHERE e1_final_field IS NOT NULL AND e3_irs_field_mode IS NOT NULL),1) pct_final_eq_irs_field,
  round(100*avg((substr(e1_final_field,1,1) = substr(e3_irs_field_mode,1,1))::INT) FILTER (WHERE e1_final_field IS NOT NULL AND e3_irs_field_mode IS NOT NULL),1) pct_same_major,
  count(*) FILTER (WHERE e5_padded IS NOT NULL AND e3_irs_field_mode IS NOT NULL) n_pad_and_irs,
  round(100*avg((e5_padded = e3_irs_field_mode)::INT) FILTER (WHERE e5_padded IS NOT NULL AND e3_irs_field_mode IS NOT NULL),1) pct_pad_eq_irs_field,
  count(*) FILTER (WHERE e1_final_field IS NOT NULL AND e5_padded IS NOT NULL) n_final_and_pad,
  round(100*avg((e1_final_field = e5_padded)::INT) FILTER (WHERE e1_final_field IS NOT NULL AND e5_padded IS NOT NULL),1) pct_final_eq_pad,
  round(100*avg((e2_n_distinct > 1)::INT) FILTER (WHERE e2_n_distinct >= 1),1) pct_eins_final_changes_over_time
FROM rc_cases WHERE kind='spec4' GROUP BY src")

# does the raw spec4 code persist across vintages within an EIN, and what does the IRS later report?
run("27e_spec4_irs_followup", "
SELECT c.code legacy_code, c.e1_final_field final_field, c.e3_irs_code_mode irs_code_later, count(*) n_eins
FROM rc_cases c WHERE c.src='legacy' AND c.kind='spec4' AND c.e3_irs_code_mode IS NOT NULL
GROUP BY ALL ORDER BY n_eins DESC LIMIT 40")

# invalid codes: what valid code does the same EIN carry elsewhere? (candidate code-level crosswalk)
run("27f_invalid_to_history", "
SELECT src, kind, code, resolved, res_method, count(*) n_eins,
  round(100*count(*)/sum(count(*)) OVER (PARTITION BY src, code),1) pct_of_code
FROM rc_cases WHERE kind IN ('invalid3','invalid4','undef3','stub','nonalpha')
GROUP BY src, kind, code, resolved, res_method QUALIFY sum(count(*)) OVER (PARTITION BY src, code) >= 20
ORDER BY sum(count(*)) OVER (PARTITION BY src, code) DESC, n_eins DESC LIMIT 150")

# ---- unresolved, by frequency (input to mission-statement review) ---------------------
run("27g_unresolved_by_code", "
SELECT src, kind, code, count(*) n_eins, sum(n_vintages) n_rows, max(last_vintage) last_seen
FROM rc_cases WHERE res_method = 'unresolved' GROUP BY ALL ORDER BY n_eins DESC")
cat("\nDone.\n")

# how good is padding? compare padded guess with NTEEFINAL-derived field, same EIN
run("27h_padding_accuracy", "
SELECT src,
  count(*) FILTER (WHERE e5_padded IS NOT NULL AND coalesce(e1_final_field, e2_final_field) IS NOT NULL) n_compared,
  round(100*avg((e5_padded = coalesce(e1_final_field, e2_final_field))::INT) FILTER (WHERE e5_padded IS NOT NULL AND coalesce(e1_final_field, e2_final_field) IS NOT NULL),1) pct_pad_eq_final,
  round(100*avg((substr(e5_padded,1,2) = substr(coalesce(e1_final_field, e2_final_field),1,2))::INT) FILTER (WHERE e5_padded IS NOT NULL AND coalesce(e1_final_field, e2_final_field) IS NOT NULL),1) pct_same_letter_digit
FROM rc_cases WHERE kind='spec4' GROUP BY src")
run("27i_padding_errors_by_code", "
SELECT code, e5_padded padded, coalesce(e1_final_field, e2_final_field) final_field, count(*) n_eins
FROM rc_cases WHERE kind='spec4' AND e5_padded IS NOT NULL AND coalesce(e1_final_field, e2_final_field) IS NOT NULL
GROUP BY ALL ORDER BY n_eins DESC LIMIT 40")
