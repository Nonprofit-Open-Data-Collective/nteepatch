# 04_audit.R
# NTEE audit. Writes CSV tables to output/ and leaves analysis tables in the DB.
#
# Analysis panel (`audit_panel`): one row per (vintage, EIN), non-duplicate files only.
#   1989-06 .. 2022-08  raw NCCS legacy files   -> IRS code not published; NCCS NTEECC / NTEEFINAL
#   2023-06 .. 2026-12  raw IRS monthly extracts -> IRS NTEE_CD
# Processed NCCS files, unified BMF and the NCCS NTEE-resolved crosswalk are used as cross-checks.
#
# Run:  Rscript D:/BMF_NTEE_AUDIT/scripts/04_audit.R
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output"); dir.create(OUT, showWarnings = FALSE)
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
on.exit(dbDisconnect(con, shutdown = TRUE))
dbExecute(con, sprintf("SET temp_directory='%s'", file.path(ROOT, "tmp")))
dbExecute(con, "SET memory_limit='24GB'")
run <- function(name, sql) {
  t0 <- Sys.time(); d <- dbGetQuery(con, sql)
  write.csv(d, file.path(OUT, paste0(name, ".csv")), row.names = FALSE, na = "")
  cat(sprintf("\n## %s (%d rows, %.0fs)\n", name, nrow(d), as.numeric(difftime(Sys.time(), t0, units = "secs"))))
  print(utils::head(d, 60), row.names = FALSE); invisible(d)
}

# ---------------------------------------------------------------------------
# 0. Panel
# ---------------------------------------------------------------------------
dbExecute(con, "
CREATE OR REPLACE TABLE audit_panel AS
SELECT ein2, vintage_ym, family, source_id, subsection, state,
       ntee_irs, ntee_nccs_cc, ntee_nccs_final, ntee_src,
       ntee_irs_orig, ntee_nccs_cc_orig, ntee_nccs_final_orig, ntee_src_orig,
       ntee3(ntee_irs) AS irs3, ntee3(ntee_nccs_cc) AS cc3, ntee3(ntee_nccs_final) AS final3,
       CASE WHEN family = 'raw_irs_monthly' THEN ntee3(ntee_irs) ELSE ntee3(ntee_nccs_cc) END AS code3,
       CASE WHEN family = 'raw_irs_monthly' THEN ntee_irs ELSE ntee_nccs_cc END AS code_raw
FROM bmf_long b
WHERE family IN ('raw_nccs_legacy', 'raw_irs_monthly') AND ein2 IS NOT NULL
  AND source_id IN (SELECT source_id FROM sources WHERE duplicate_of IS NULL)
QUALIFY row_number() OVER (PARTITION BY source_id, ein2 ORDER BY (code3 IS NULL), code_raw) = 1")

vint <- dbGetQuery(con, "SELECT DISTINCT vintage_ym FROM audit_panel ORDER BY 1")$vintage_ym
LATEST <- tail(vint, 1); FIRST_IRS <- dbGetQuery(con, "SELECT min(vintage_ym) v FROM audit_panel WHERE family='raw_irs_monthly'")$v
LAST_LEGACY <- dbGetQuery(con, "SELECT max(vintage_ym) v FROM audit_panel WHERE family='raw_nccs_legacy'")$v
cat("Panel vintages:", length(vint), " latest:", LATEST, " first IRS:", FIRST_IRS, " last legacy:", LAST_LEGACY, "\n")

# ---------------------------------------------------------------------------
# 1. Missingness of every NTEE version, by source and vintage (all families)
# ---------------------------------------------------------------------------
run("01_missing_by_source_vintage", "
SELECT b.family, b.vintage_ym, b.source_id, s.duplicate_of IS NOT NULL AS is_duplicate_file, count(*) AS n_rows,
  round(100 * avg((ntee_irs        IS NULL)::INT), 2) AS pct_missing_ntee_irs,
  round(100 * avg((ntee_nccs_cc    IS NULL)::INT), 2) AS pct_missing_ntee_nccs_cc,
  round(100 * avg((ntee_nccs_final IS NULL)::INT), 2) AS pct_missing_ntee_nccs_final,
  round(100 * avg((ntee_nccs_clean IS NULL)::INT), 2) AS pct_missing_ntee_nccs_clean,
  round(100 * avg((ntee_v2         IS NULL)::INT), 2) AS pct_missing_ntee_v2,
  round(100 * avg((ntee_unified_raw IS NULL)::INT), 2) AS pct_missing_ntee_unified_raw,
  count(*) FILTER (WHERE ntee3(coalesce(ntee_irs, ntee_nccs_cc, ntee_nccs_final, ntee_unified_raw)) IS NULL
                     AND coalesce(ntee_irs, ntee_nccs_cc, ntee_nccs_final, ntee_unified_raw) IS NOT NULL) AS n_malformed_code
FROM bmf_long b JOIN sources s USING (source_id)
GROUP BY ALL ORDER BY family, vintage_ym")

# primary-code missingness in the panel, overall and by 501(c) type
run("02_panel_missing_by_vintage", "
SELECT vintage_ym, family, count(*) n_orgs,
  count(*) FILTER (WHERE code_raw IS NULL) n_missing,
  round(100 * avg((code_raw IS NULL)::INT), 2) pct_missing,
  round(100 * avg((code_raw IS NULL)::INT) FILTER (WHERE subsection = '03'), 2) pct_missing_c3,
  round(100 * avg((code_raw IS NULL)::INT) FILTER (WHERE subsection <> '03'), 2) pct_missing_non_c3,
  round(100 * avg((code_raw IS NOT NULL AND code3 IS NULL)::INT), 3) pct_malformed,
  round(100 * avg((code3 LIKE 'Z%')::INT), 2) pct_z99_unclassified
FROM audit_panel GROUP BY ALL ORDER BY vintage_ym")

run("03_missing_by_subsection_latest", sprintf("
SELECT subsection, count(*) n_orgs, count(*) FILTER (WHERE code_raw IS NULL) n_missing,
  round(100 * avg((code_raw IS NULL)::INT), 2) pct_missing
FROM audit_panel WHERE vintage_ym = '%s' GROUP BY 1 ORDER BY n_orgs DESC", LATEST))

# legacy NTEESRC: provenance of NCCS codes in legacy files
run("04_legacy_nteesrc_by_vintage", "
SELECT vintage_ym, coalesce(ntee_src, '<missing>') ntee_src, count(*) n,
  round(100 * count(*) / sum(count(*)) OVER (PARTITION BY vintage_ym), 2) pct
FROM audit_panel WHERE family = 'raw_nccs_legacy' GROUP BY vintage_ym, 2 ORDER BY vintage_ym, n DESC")

# ---------------------------------------------------------------------------
# 2. Org history: first/last seen, codes ever observed
# ---------------------------------------------------------------------------
dbExecute(con, "
CREATE OR REPLACE TABLE audit_org AS
SELECT ein2, min(vintage_ym) first_seen, max(vintage_ym) last_seen, count(*) n_vintages,
  count(code3) n_vintages_coded,
  min(vintage_ym) FILTER (WHERE family='raw_irs_monthly') first_seen_irs,
  count(*) FILTER (WHERE family='raw_nccs_legacy') n_legacy_vintages,
  count(cc3) FILTER (WHERE family='raw_nccs_legacy') n_legacy_coded,
  count(irs3) FILTER (WHERE family='raw_irs_monthly') n_irs_coded,
  count(DISTINCT code3) n_distinct_code3,
  count(DISTINCT substr(code3, 1, 1)) n_distinct_major,
  arg_max(code3, vintage_ym) FILTER (WHERE code3 IS NOT NULL) last_code3,
  max(vintage_ym) FILTER (WHERE code3 IS NOT NULL) last_coded_vintage,
  arg_max(cc3, vintage_ym) FILTER (WHERE cc3 IS NOT NULL AND family='raw_nccs_legacy') last_legacy_code3,
  arg_max(irs3, vintage_ym) FILTER (WHERE irs3 IS NOT NULL AND family='raw_irs_monthly') last_irs_code3
FROM audit_panel GROUP BY ein2")

# ---------------------------------------------------------------------------
# 3. Current gaps: can they be filled from history?
# ---------------------------------------------------------------------------
dbExecute(con, sprintf("
CREATE OR REPLACE TABLE audit_gaps_latest AS
SELECT p.ein2, p.subsection, p.state, p.ntee_irs, o.*  EXCLUDE (ein2),
  -- any code seen in any other source (processed, unified) for this EIN
  x.ntee_any_other, cw.ntee_most_recent AS xwalk_ntee_most_recent
FROM audit_panel p JOIN audit_org o USING (ein2)
LEFT JOIN (SELECT ein2, arg_max(ntee3(coalesce(ntee_nccs_clean, ntee_unified_raw, ntee_irs, ntee_nccs_cc)), vintage_ym)
                    FILTER (WHERE ntee3(coalesce(ntee_nccs_clean, ntee_unified_raw, ntee_irs, ntee_nccs_cc)) IS NOT NULL) ntee_any_other
           FROM bmf_long WHERE family IN ('nccs_processed_current','nccs_processed_legacy','unified') GROUP BY ein2) x USING (ein2)
LEFT JOIN (SELECT \"EIN2\" ein2, ntee_most_recent FROM src.ntee_resolved_crosswalk) cw USING (ein2)
WHERE p.vintage_ym = '%s' AND p.code3 IS NULL", LATEST))

run("05_gapfill_latest_summary", "
SELECT count(*) n_missing_latest,
  count(*) FILTER (WHERE last_code3 IS NOT NULL) n_fill_from_panel_history,
  round(100 * avg((last_code3 IS NOT NULL)::INT), 2) pct_fill_from_panel_history,
  count(*) FILTER (WHERE last_irs_code3 IS NOT NULL) n_fill_from_earlier_irs,
  count(*) FILTER (WHERE last_legacy_code3 IS NOT NULL) n_fill_from_legacy_nccs,
  count(*) FILTER (WHERE last_code3 IS NULL AND ntee_any_other IS NOT NULL) n_fill_only_from_processed_or_unified,
  count(*) FILTER (WHERE coalesce(last_code3, ntee_any_other) IS NULL AND xwalk_ntee_most_recent IS NOT NULL) n_fill_only_from_nccs_crosswalk,
  count(*) FILTER (WHERE coalesce(last_code3, ntee_any_other, xwalk_ntee_most_recent) IS NULL) n_unfillable,
  round(100 * avg((coalesce(last_code3, ntee_any_other, xwalk_ntee_most_recent) IS NULL)::INT), 2) pct_unfillable
FROM audit_gaps_latest")

run("06_gapfill_by_entry_cohort", sprintf("
SELECT CASE WHEN first_seen >= '%s' THEN 'A: first seen %s+ (IRS era)'
            WHEN first_seen >= '2017-01' THEN 'B: first seen 2017-2022'
            WHEN first_seen >= '2008-01' THEN 'C: first seen 2008-2016'
            ELSE 'D: first seen before 2008' END cohort,
  count(*) n_missing_latest,
  round(100 * avg((last_code3 IS NOT NULL)::INT), 1) pct_fillable_panel,
  round(100 * avg((last_irs_code3 IS NOT NULL)::INT), 1) pct_had_irs_code_earlier,
  round(100 * avg((last_legacy_code3 IS NOT NULL)::INT), 1) pct_had_legacy_nccs_code,
  round(100 * avg((n_legacy_vintages > 0 AND n_legacy_coded = 0)::INT), 1) pct_in_legacy_but_never_coded,
  round(100 * avg((coalesce(last_code3, ntee_any_other, xwalk_ntee_most_recent) IS NULL)::INT), 1) pct_unfillable
FROM audit_gaps_latest GROUP BY 1 ORDER BY 1", FIRST_IRS, FIRST_IRS))

run("07_gapfill_by_last_coded_vintage", "
SELECT coalesce(substr(last_coded_vintage, 1, 4), 'never') last_coded_year, count(*) n
FROM audit_gaps_latest GROUP BY 1 ORDER BY 1")

run("08_gaps_latest_by_subsection", "
SELECT subsection, count(*) n_missing, round(100 * avg((last_code3 IS NOT NULL)::INT), 1) pct_fillable,
  round(100 * avg((first_seen >= (SELECT min(vintage_ym) FROM audit_panel WHERE family='raw_irs_monthly'))::INT), 1) pct_new_in_irs_era
FROM audit_gaps_latest GROUP BY 1 ORDER BY 2 DESC LIMIT 25")

# ---------------------------------------------------------------------------
# 4. When do codes go missing? Transitions between consecutive panel vintages
# ---------------------------------------------------------------------------
dbExecute(con, "
CREATE OR REPLACE TABLE audit_transitions AS
WITH v AS (SELECT vintage_ym, lag(vintage_ym) OVER (ORDER BY vintage_ym) prev_ym
           FROM (SELECT DISTINCT vintage_ym FROM audit_panel)),
cur AS (SELECT p.*, v.prev_ym FROM audit_panel p JOIN v USING (vintage_ym))
SELECT c.vintage_ym, c.prev_ym, c.family, pr.family prev_family, c.ein2, pr.code3 prev_code3, c.code3,
  pr.code_raw IS NOT NULL prev_has, c.code_raw IS NOT NULL cur_has
FROM cur c JOIN audit_panel pr ON pr.ein2 = c.ein2 AND pr.vintage_ym = c.prev_ym")

run("09_transitions_by_vintage", "
SELECT vintage_ym, prev_ym, prev_family || '->' || family AS series, count(*) n_orgs_both,
  count(*) FILTER (WHERE prev_has AND NOT cur_has) n_code_dropped,
  count(*) FILTER (WHERE NOT prev_has AND cur_has) n_code_added,
  count(*) FILTER (WHERE prev_code3 IS NOT NULL AND code3 IS NOT NULL AND prev_code3 <> code3) n_code3_changed,
  count(*) FILTER (WHERE prev_code3 IS NOT NULL AND code3 IS NOT NULL AND substr(prev_code3,1,1) <> substr(code3,1,1)) n_major_changed,
  round(100 * avg((prev_code3 <> code3)::INT) FILTER (WHERE prev_code3 IS NOT NULL AND code3 IS NOT NULL), 3) pct_code3_changed
FROM audit_transitions GROUP BY ALL ORDER BY vintage_ym")

# seam: last legacy file vs first IRS file, same EIN
run("10_seam_legacy_vs_irs", sprintf("
SELECT count(*) n_both,
  count(*) FILTER (WHERE l.cc3 IS NOT NULL) n_legacy_coded,
  count(*) FILTER (WHERE i.irs3 IS NOT NULL) n_irs_coded,
  count(*) FILTER (WHERE l.cc3 IS NOT NULL AND i.irs3 IS NULL) n_legacy_coded_irs_missing,
  count(*) FILTER (WHERE l.cc3 IS NULL AND i.irs3 IS NOT NULL) n_legacy_missing_irs_coded,
  round(100 * avg((l.cc3 = i.irs3)::INT) FILTER (WHERE l.cc3 IS NOT NULL AND i.irs3 IS NOT NULL), 2) pct_code3_agree,
  round(100 * avg((substr(l.cc3,1,1) = substr(i.irs3,1,1))::INT) FILTER (WHERE l.cc3 IS NOT NULL AND i.irs3 IS NOT NULL), 2) pct_major_agree
FROM audit_panel l JOIN audit_panel i USING (ein2)
WHERE l.vintage_ym = '%s' AND i.vintage_ym = '%s'", LAST_LEGACY, FIRST_IRS))

run("11_seam_irs_missing_by_legacy_nteesrc", sprintf("
SELECT coalesce(l.ntee_src, '<missing>') legacy_ntee_src, count(*) n_both,
  round(100 * avg((i.irs3 IS NULL)::INT), 2) pct_irs_missing_next,
  round(100 * avg((l.cc3 = i.irs3)::INT) FILTER (WHERE i.irs3 IS NOT NULL AND l.cc3 IS NOT NULL), 2) pct_agree
FROM audit_panel l JOIN audit_panel i USING (ein2)
WHERE l.vintage_ym = (SELECT max(vintage_ym) FROM audit_panel WHERE family='raw_nccs_legacy' AND ntee_src IS NOT NULL)
  AND i.vintage_ym = '%s' GROUP BY 1 ORDER BY 2 DESC", FIRST_IRS))

# ---------------------------------------------------------------------------
# 5. How often do codes change within orgs?
# ---------------------------------------------------------------------------
run("12_changes_per_org_distribution", "
SELECT n_distinct_code3, count(*) n_orgs, round(100 * count(*) / sum(count(*)) OVER (), 2) pct
FROM audit_org WHERE n_vintages_coded >= 2 GROUP BY 1 ORDER BY 1")

run("13_changes_per_org_by_era", "
WITH t AS (
  SELECT ein2,
    CASE WHEN family='raw_nccs_legacy' AND prev_family='raw_nccs_legacy' THEN 'legacy (NCCS NTEECC)'
         WHEN family='raw_irs_monthly' AND prev_family='raw_irs_monthly' THEN 'IRS era (NTEE_CD)'
         ELSE 'seam legacy->IRS' END era,
    (prev_code3 <> code3)::INT chg, (substr(prev_code3,1,1) <> substr(code3,1,1))::INT majchg
  FROM audit_transitions WHERE prev_code3 IS NOT NULL AND code3 IS NOT NULL)
SELECT era, count(DISTINCT ein2) n_orgs, count(*) n_transitions,
  sum(chg) n_code3_changes, round(100 * avg(chg), 3) pct_transitions_changed,
  sum(majchg) n_major_changes, round(100 * avg(majchg), 3) pct_transitions_major_changed,
  count(DISTINCT ein2) FILTER (WHERE chg = 1) n_orgs_with_any_change
FROM t GROUP BY 1 ORDER BY 1")

run("14_top_code_changes", "
SELECT prev_code3, code3, count(*) n FROM audit_transitions
WHERE prev_code3 IS NOT NULL AND code3 IS NOT NULL AND prev_code3 <> code3
GROUP BY 1, 2 ORDER BY n DESC LIMIT 40")

run("15_major_group_change_matrix", "
SELECT substr(prev_code3,1,1) from_major, substr(code3,1,1) to_major, count(*) n FROM audit_transitions
WHERE prev_code3 IS NOT NULL AND code3 IS NOT NULL AND substr(prev_code3,1,1) <> substr(code3,1,1)
GROUP BY 1, 2 ORDER BY n DESC LIMIT 40")

# flip-flops: org that returns to an earlier code (A -> B -> A)
run("16_flipflops", "
WITH s AS (SELECT ein2, vintage_ym, code3, lag(code3) OVER w p1, lag(code3, 2) OVER w p2
           FROM audit_panel WHERE code3 IS NOT NULL WINDOW w AS (PARTITION BY ein2 ORDER BY vintage_ym))
SELECT count(DISTINCT ein2) FILTER (WHERE code3 = p2 AND code3 <> p1) n_orgs_flipflop,
       count(*) FILTER (WHERE code3 = p2 AND code3 <> p1) n_flipflop_events FROM s")

# ---------------------------------------------------------------------------
# 6. Cross-checks against NCCS products
# ---------------------------------------------------------------------------
run("17_crosswalk_vs_audit_latest_gaps", "
SELECT (xwalk_ntee_most_recent IS NOT NULL) xwalk_has_code, (last_code3 IS NOT NULL) audit_has_code,
  count(*) n, round(100 * avg((substr(xwalk_ntee_most_recent,1,3) = last_code3)::INT) FILTER
     (WHERE xwalk_ntee_most_recent IS NOT NULL AND last_code3 IS NOT NULL), 2) pct_agree
FROM audit_gaps_latest GROUP BY 1, 2 ORDER BY 1, 2")

run("18_irs_current_vs_raw_latest", sprintf("
SELECT count(*) n_irs_current, count(r.ein2) n_in_raw_latest,
  count(*) FILTER (WHERE c.ntee_irs IS DISTINCT FROM r.ntee_irs AND r.ein2 IS NOT NULL) n_ntee_differs
FROM (SELECT ein2, any_value(ntee_irs) ntee_irs FROM bmf_long WHERE family='irs_current' GROUP BY 1) c
LEFT JOIN (SELECT ein2, any_value(ntee_irs) ntee_irs FROM bmf_long WHERE source_id='raw_irs_monthly_%s' GROUP BY 1) r USING (ein2)",
  gsub("-", "_", LATEST)))

# ---------------------------------------------------------------------------
# 7. Original (as-published) code forms: shape of every NTEE version, by family,
#    with how it was standardized. Non-standard forms (commas, 5-char NTEEFINAL,
#    2-char stubs, 4th-char suffixes) are kept verbatim in the *_orig columns.
# ---------------------------------------------------------------------------
run("19_ntee_orig_forms", "
WITH u AS (
  SELECT family, 'ntee_irs' field, ntee_irs_orig o, ntee_irs s FROM bmf_long
  UNION ALL SELECT family, 'ntee_nccs_cc', ntee_nccs_cc_orig, ntee_nccs_cc FROM bmf_long
  UNION ALL SELECT family, 'ntee_nccs_final', ntee_nccs_final_orig, ntee_nccs_final FROM bmf_long
  UNION ALL SELECT family, 'ntee_nccs_clean', ntee_nccs_clean_orig, ntee_nccs_clean FROM bmf_long
  UNION ALL SELECT family, 'ntee_unified_raw', ntee_unified_raw_orig, ntee_unified_raw FROM bmf_long)
, g AS (
  SELECT family, field,
    CASE WHEN o IS NULL THEN '<NULL>' WHEN trim(o) = '' THEN '<blank>'
         ELSE regexp_replace(regexp_replace(trim(o), '[A-Za-z]', 'A', 'g'), '[0-9]', '9', 'g') END orig_form,
    count(*) n, any_value(o) example_orig, any_value(s) example_std, any_value(ntee3(s)) example_ntee3
  FROM u GROUP BY ALL)
-- drop fields a family never carries (all NULL)
SELECT * FROM g
WHERE (family, field) IN (SELECT family, field FROM g WHERE orig_form <> '<NULL>')
ORDER BY family, field, n DESC")

# ---------------------------------------------------------------------------
# 8. Validity against the NCCS NTEE-CC reference list (rev. May 2005)
#    reference/ntee_cc_2005.csv, parsed from ntee-two-page-2005.pdf
# ---------------------------------------------------------------------------
dbExecute(con, "CREATE OR REPLACE TABLE ref_ntee_cc_2005 AS
                SELECT * FROM read_csv('D:/BMF_NTEE_AUDIT/reference/ntee_cc_2005.csv', all_varchar = true)")

run("20_validity_vs_ntee_cc_2005", "
WITH u AS (
  SELECT family, vintage_ym, 'ntee_irs' field, ntee3(ntee_irs) c FROM bmf_long WHERE ntee_irs IS NOT NULL
  UNION ALL SELECT family, vintage_ym, 'ntee_nccs_cc', ntee3(ntee_nccs_cc) FROM bmf_long WHERE ntee_nccs_cc IS NOT NULL
  UNION ALL SELECT family, vintage_ym, 'ntee_nccs_final', ntee3(ntee_nccs_final) FROM bmf_long WHERE ntee_nccs_final IS NOT NULL
  UNION ALL SELECT family, vintage_ym, 'ntee_nccs_clean', ntee3(ntee_nccs_clean) FROM bmf_long WHERE ntee_nccs_clean IS NOT NULL)
SELECT family, field, substr(vintage_ym, 1, 4) yr, count(*) n_coded,
  round(100 * avg((c IS NULL)::INT), 3) pct_malformed,
  round(100 * avg((c IS NOT NULL AND c NOT IN (SELECT ntee3 FROM ref_ntee_cc_2005))::INT), 3) pct_not_in_2005_list
FROM u GROUP BY ALL ORDER BY family, field, yr")

run("21_codes_not_in_2005_list", "
WITH u AS (
  SELECT family, 'ntee_irs' field, ntee_irs s, ntee_irs_orig o FROM bmf_long WHERE ntee_irs IS NOT NULL
  UNION ALL SELECT family, 'ntee_nccs_cc', ntee_nccs_cc, ntee_nccs_cc_orig FROM bmf_long WHERE ntee_nccs_cc IS NOT NULL
  UNION ALL SELECT family, 'ntee_nccs_final', ntee_nccs_final, ntee_nccs_final_orig FROM bmf_long WHERE ntee_nccs_final IS NOT NULL)
SELECT family, field, coalesce(ntee3(s), '<malformed>') ntee3, count(*) n, any_value(o) example_orig,
  min(o) min_orig, max(o) max_orig
FROM u WHERE ntee3(s) IS NULL OR ntee3(s) NOT IN (SELECT ntee3 FROM ref_ntee_cc_2005)
GROUP BY ALL ORDER BY n DESC LIMIT 100")

# How do 4- and 5-character forms relate to the 3-character code in the SAME row?
#   legacy: NTEEFINAL (5-char, e.g. I0360) vs NTEECC; IRS: NTEE_CD 4-char forms by 4th char type
run("22_long_form_structure_legacy", "
SELECT vintage_ym, length(ntee_nccs_final) len_final, length(ntee_nccs_cc) len_cc, count(*) n,
  round(100 * avg((substr(ntee_nccs_final, 1, 3) = substr(ntee_nccs_cc, 1, 3))::INT), 1) pct_first3_eq_cc,
  round(100 * avg((substr(ntee_nccs_final, 1, 1) || substr(ntee_nccs_final, 4, 2) = substr(ntee_nccs_cc, 1, 3))::INT), 1) pct_letter_plus_last2_eq_cc,
  round(100 * avg((substr(ntee_nccs_final, 2, 2) BETWEEN '01' AND '19')::INT), 1) pct_pos23_common_code,
  any_value(ntee_nccs_final_orig) ex_final, any_value(ntee_nccs_cc_orig) ex_cc
FROM bmf_long WHERE family = 'raw_nccs_legacy' AND length(ntee_nccs_final) >= 4
GROUP BY ALL ORDER BY vintage_ym, n DESC")

run("23_long_form_structure_irs", "
SELECT CASE WHEN length(ntee_irs) = 4 AND regexp_matches(ntee_irs, '^[A-Z][0-9A-Z]{2}[A-Z]$') THEN '4th char letter'
            WHEN length(ntee_irs) = 4 AND regexp_matches(ntee_irs, '^[A-Z][0-9A-Z]{2}[0-9]$') THEN '4th char digit'
            WHEN length(ntee_irs) = 2 THEN '2-char stub'
            WHEN length(ntee_irs) = 3 THEN '3-char'
            ELSE 'other' END form,
  substr(ntee_irs, 4, 1) fourth, count(*) n,
  round(100 * avg((ntee3(ntee_irs) IN (SELECT ntee3 FROM ref_ntee_cc_2005))::INT), 1) pct_first3_valid,
  round(100 * avg((substr(ntee_irs, 2, 2) BETWEEN '01' AND '19')::INT), 1) pct_pos23_common_code,
  any_value(ntee_irs_orig) example
FROM bmf_long WHERE source_id = (SELECT max(source_id) FROM sources WHERE family = 'raw_irs_monthly')
  AND ntee_irs IS NOT NULL GROUP BY ALL ORDER BY n DESC LIMIT 40")

cat("\nAudit complete. CSVs in", OUT, "\n")
