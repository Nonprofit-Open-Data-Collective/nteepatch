# 28_workflow_guide_tables.R: tables for analysis/guide/workflow_guide.qmd.
# Routes every EIN in ntee_best to one of five scenarios (first match wins):
#   5 none            no usable code anywhere (never coded, or only Z99 / unresolvable codes)
#   4 inconsistent    two or more valid field codes over the org's history
#   1 consistent      one field code, and every observed code is a valid 3-character code
#   2 invalid, reliable fix   one field code; nonstandard codes decoded by a deterministic rule, or the field is
#                     confirmed by a valid code (truly invalid codes are dropped); or invalid-only orgs fixed at high confidence
#   3 invalid, weaker fix     one field code that rests on padding alone; or invalid-only orgs fixed at medium/low
#                     confidence (code crosswalk, group siblings, history, mission review)
# Writes output/workflow_guide/*.csv. Reads the DuckDB database (not in the repo).
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output/workflow_guide"); dir.create(OUT, showWarnings = FALSE)
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
on.exit(dbDisconnect(con, shutdown = TRUE))
dbExecute(con, sprintf("SET temp_directory='%s'", file.path(ROOT, "tmp"))); dbExecute(con, "SET memory_limit='24GB'")
q <- function(s) dbGetQuery(con, s); w <- function(d, f) write.csv(d, file.path(OUT, f), row.names = FALSE, na = "")

# ---- inputs: the panel
w(q("SELECT family, count(DISTINCT source_id) n_files, min(vintage_ym) first_vintage, max(vintage_ym) last_vintage,
       count(*) n_rows, count(DISTINCT ein2) n_eins FROM bmf_long GROUP BY family ORDER BY family"), "profile_sources.csv")
w(q("SELECT kind, count(*) n_obs, count(DISTINCT ein2) n_eins FROM rc_obs GROUP BY kind ORDER BY n_obs DESC"), "profile_kinds.csv")
w(q("SELECT n_years, count(*) n_eins FROM (SELECT ein2, count(DISTINCT left(vintage_ym, 4)) n_years FROM rc_obs GROUP BY ein2)
     GROUP BY n_years ORDER BY n_years"), "profile_years_per_ein.csv")

# ---- per-EIN flags
dbExecute(con, "
CREATE OR REPLACE TEMP TABLE ein_flags AS
SELECT ein2,
  count(*) FILTER (kind = 'valid3' AND code <> 'Z99') n_valid3,
  count(*) FILTER (kind = 'valid3mod') n_mod,
  count(*) FILTER (kind = 'spec4' AND length(final) = 5 AND final LIKE code || '%') n_spec_final,
  count(*) FILTER (kind = 'five') n_five,
  count(*) FILTER (kind = 'spec4' AND NOT coalesce(length(final) = 5 AND final LIKE code || '%', false)) n_spec_pad,
  count(*) FILTER (kind IN ('invalid3','invalid4','stub','undef3','nonalpha')) n_bad
FROM rc_obs WHERE code IS NOT NULL GROUP BY ein2")
dbExecute(con, "
CREATE OR REPLACE TEMP TABLE ein_route AS
SELECT b.ein2, b.category, b.confidence, b.method, b.conflict_class, b.has_mission, f.*  EXCLUDE (ein2),
  CASE
    WHEN b.best_ntee IS NULL OR (b.conflict_class IS NULL AND (b.method LIKE 'mission review, uncoded org%' OR b.method LIKE '%, wave W%')) THEN '5 none'
    WHEN b.conflict_class LIKE 'conflict%' THEN '4 inconsistent'
    WHEN b.method LIKE 'mission review (%' OR b.method LIKE 'invalid code resolved%'
      THEN CASE WHEN b.confidence = 'high' THEN '2 invalid, reliable fix' ELSE '3 invalid, weaker fix' END
    WHEN coalesce(f.n_mod + f.n_spec_final + f.n_five + f.n_spec_pad + f.n_bad, 0) = 0 THEN '1 consistent, valid'
    WHEN f.n_valid3 + f.n_mod + f.n_spec_final + f.n_five > 0 THEN '2 invalid, reliable fix'
    ELSE '3 invalid, weaker fix' END scenario,
  CASE
    WHEN b.best_ntee IS NULL THEN regexp_replace(b.method, ' \\(.*$', '')
    WHEN b.method LIKE 'name review%' THEN 'coded from name'
    WHEN b.method LIKE 'mission review, uncoded org%' THEN 'coded from mission'
    WHEN b.conflict_class IS NULL AND b.method LIKE '%, wave W%' THEN 'coded from mission + programs'
    WHEN b.conflict_class LIKE 'conflict%' THEN
      CASE WHEN b.method LIKE 'hybrid%' THEN 'hybrid rule' WHEN b.method LIKE 'subsection%' THEN 'subsection rule'
           ELSE regexp_replace(b.method, '(;| \\(|, conflicting).*$', '') END
    WHEN b.method LIKE 'invalid code resolved%' THEN regexp_replace(b.method, 'invalid code resolved: ', '')
    WHEN b.method LIKE '%, wave W%' THEN 'mission + programs review'
    WHEN b.method LIKE 'mission review (%' THEN 'mission review of ambiguous code'
    WHEN coalesce(f.n_mod + f.n_spec_final + f.n_five + f.n_spec_pad + f.n_bad, 0) = 0 THEN 'single valid code'
    WHEN f.n_spec_final + f.n_five > 0 THEN 'specialty code decoded with NTEEFINAL'
    WHEN f.n_mod > 0 AND f.n_spec_pad = 0 AND f.n_bad = 0 THEN '4th-character modifier dropped'
    WHEN f.n_valid3 > 0 AND f.n_spec_pad > 0 THEN 'specialty code padded, confirmed by a valid code'
    WHEN f.n_valid3 + f.n_mod > 0 THEN 'invalid code dropped, valid history used'
    ELSE 'specialty code padded, no confirmation' END path
FROM ntee_best b LEFT JOIN ein_flags f USING (ein2)")
w(q("SELECT scenario, count(*) n_eins, round(100 * count(*) / sum(count(*)) OVER (), 2) pct FROM ein_route GROUP BY 1 ORDER BY 1"), "scenario_counts.csv")
w(q("SELECT scenario, path, confidence, category, count(*) n_eins FROM ein_route GROUP BY ALL ORDER BY scenario, n_eins DESC"), "scenario_paths.csv")
w(q("SELECT scenario, category, count(*) n_eins FROM ein_route GROUP BY ALL ORDER BY ALL"), "scenario_by_category.csv")
w(q("SELECT scenario, path, count(*) n_eins, round(100 * avg((n_valid3 > 0)::INT), 1) pct_also_has_valid3 FROM ein_route WHERE scenario < '4' GROUP BY ALL ORDER BY ALL"), "ev_path_confirmation.csv")
w(q("SELECT scenario, has_mission, count(*) n_eins FROM ein_route GROUP BY ALL ORDER BY ALL"), "scenario_by_mission.csv")

# ---- evidence: 4th-character modifiers (E300 -> E30): does the stripped code match the org's valid codes?
w(q("
WITH m AS (SELECT DISTINCT ein2, left(code, 3) stripped FROM rc_obs WHERE kind = 'valid3mod'),
v AS (SELECT DISTINCT ein2, code FROM rc_obs WHERE kind = 'valid3')
SELECT count(DISTINCT m.ein2) n_eins_with_valid_codes,
  round(100 * count(DISTINCT m.ein2) FILTER (v.code = m.stripped) / count(DISTINCT m.ein2), 1) pct_stripped_matches_a_valid_code
FROM m JOIN v USING (ein2)"), "ev_valid3mod.csv")
# ---- evidence: letter O keyed as zero (052 -> O52)
w(q("
WITH z AS (SELECT ein2, code FROM rc_obs WHERE kind = 'nonalpha' AND code SIMILAR TO '0[0-9][0-9]'),
v AS (SELECT DISTINCT ein2, code FROM rc_obs WHERE kind = 'valid3')
SELECT z.code, count(DISTINCT z.ein2) n_eins,
  count(DISTINCT z.ein2) FILTER (z.ein2 IN (SELECT ein2 FROM v)) n_with_valid,
  count(DISTINCT z.ein2) FILTER (EXISTS (SELECT 1 FROM v WHERE v.ein2 = z.ein2 AND v.code = 'O' || substr(z.code, 2))) n_valid_is_O
FROM z GROUP BY 1 ORDER BY 2 DESC"), "ev_letter_o.csv")
# ---- evidence: subsection rule coverage
w(q("SELECT regexp_extract(method, '501\\(c\\)\\((\\d+)\\)', 1) subsection, conflict_class, confidence, count(*) n_eins
     FROM ntee_best WHERE method LIKE 'subsection%' GROUP BY ALL ORDER BY 1, 2"), "ev_subsection_rule.csv")
# ---- what is left to review: category 2 and 3 by evidence available
dbExecute(con, "CREATE OR REPLACE TEMP TABLE rest AS
  SELECT r.ein2, r.scenario, r.category, r.confidence, r.has_mission, p.ein2 IS NOT NULL has_programs,
         m.mission_src
  FROM ein_route r LEFT JOIN efile_programs p USING (ein2) LEFT JOIN efile_mission m USING (ein2)
  WHERE r.category LIKE '2%' OR r.category LIKE '3%' OR r.category LIKE '4%'")
w(q("SELECT scenario, category, confidence, has_mission, has_programs, count(*) n_eins FROM rest GROUP BY ALL ORDER BY ALL"), "remaining_review.csv")
cat("wrote", OUT, "\n"); print(read.csv(file.path(OUT, "scenario_counts.csv")))
