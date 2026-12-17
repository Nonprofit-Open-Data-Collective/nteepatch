# 09_mission_review_sample.R
# For ambiguous codes NOT resolved by within-org evidence (07_reconcile_evidence.R),
# draw up to K EINs per (src, kind, code), most frequent codes first, and attach
# the organization's most recent e-file mission statement (990 Part III line 1)
# or 990-EZ program description. Output is a review sheet for assigning codes.
#
# Also (optionally) samples RESOLVED cases per res_method so the evidence ladder itself
# can be spot-checked against missions.
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output", "mission_review"); dir.create(OUT, showWarnings = FALSE, recursive = TRUE)
K_UNRESOLVED <- 10; K_CHECK <- 25; MIN_EINS <- 5
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
on.exit(dbDisconnect(con, shutdown = TRUE))
EF <- file.path(ROOT, "data", "efile_v3_1")

# latest mission / EZ program text per EIN (all tax years)
dbExecute(con, sprintf("
CREATE OR REPLACE TABLE efile_mission AS
WITH m AS (
  SELECT EIN2 ein2, TAX_YEAR tax_year, ORG_NAME_L1 org_name, F9_03_ORG_MISSION_PURPOSE txt, '990 mission' txt_src
  FROM read_parquet('%s/F9-P03-T00-MISSION-*.parquet')
  WHERE nullif(trim(F9_03_ORG_MISSION_PURPOSE), '') IS NOT NULL
  UNION ALL
  SELECT EIN2, TAX_YEAR, ORG_NAME_L1, F9_03_PROG_DESC, '990EZ program'
  FROM read_parquet('%s/F9-P03-T02-PROGRAMS-EZ-*.parquet')
  WHERE nullif(trim(F9_03_PROG_DESC), '') IS NOT NULL)
SELECT ein2, arg_max(txt, tax_year || txt_src) mission, arg_max(txt_src, tax_year || txt_src) mission_src,
       max(tax_year) mission_year, arg_max(org_name, tax_year) efile_name, count(DISTINCT tax_year) n_years
FROM m GROUP BY ein2", EF, EF))
cat("efile_mission EINs:", dbGetQuery(con, "SELECT count(*) n FROM efile_mission")$n, "\n")

dbExecute(con, "
CREATE OR REPLACE TABLE rc_names AS
SELECT ein2, arg_max(org_name, vintage_ym) bmf_name, arg_max(subsection, vintage_ym) subsection, arg_max(state, vintage_ym) state
FROM bmf_long WHERE family IN ('raw_nccs_legacy','raw_irs_monthly') AND ein2 IN (SELECT ein2 FROM rc_cases) GROUP BY ein2")

coverage <- dbGetQuery(con, "
SELECT c.res_method = 'unresolved' unresolved, c.kind, count(*) n_cases, round(100*avg((m.ein2 IS NOT NULL)::INT),1) pct_with_mission
FROM rc_cases c LEFT JOIN efile_mission m USING (ein2) GROUP BY ALL ORDER BY 1 DESC, 3 DESC")
print(coverage); write.csv(coverage, file.path(OUT, "mission_coverage.csv"), row.names = FALSE)

# unresolved: K per code, prefer EINs that have a mission
u <- dbGetQuery(con, sprintf("
WITH c AS (
  SELECT c.*, n.bmf_name, n.subsection, n.state, m.mission, m.mission_src, m.mission_year,
         count(*) OVER (PARTITION BY c.src, c.kind, c.code) code_eins,
         row_number() OVER (PARTITION BY c.src, c.kind, c.code ORDER BY (m.mission IS NULL), hash(c.ein2)) rk
  FROM rc_cases c LEFT JOIN rc_names n USING (ein2) LEFT JOIN efile_mission m USING (ein2)
  WHERE c.res_method = 'unresolved')
SELECT src, kind, code, code_eins, ein2, code_orig, first_vintage, last_vintage, bmf_name, subsection, state,
       mission_year, mission_src, mission, NULL::VARCHAR proposed_code, NULL::VARCHAR proposed_type, NULL::VARCHAR notes
FROM c WHERE rk <= %d AND code_eins >= %d ORDER BY code_eins DESC, src, code, rk", K_UNRESOLVED, MIN_EINS))
write.csv(u, file.path(OUT, "review_unresolved.csv"), row.names = FALSE, na = "")
cat("unresolved review rows:", nrow(u), " codes:", length(unique(paste(u$src, u$code))), "\n")

# spot-check resolved methods: K per res_method x kind
s <- dbGetQuery(con, sprintf("
WITH c AS (
  SELECT c.*, n.bmf_name, m.mission, row_number() OVER (PARTITION BY c.kind, c.res_method ORDER BY hash(c.ein2 || 'chk')) rk
  FROM rc_cases c LEFT JOIN rc_names n USING (ein2) JOIN efile_mission m USING (ein2)
  WHERE c.res_method <> 'unresolved')
SELECT kind, res_method, src, code, resolved, ein2, bmf_name, mission, NULL::VARCHAR agree, NULL::VARCHAR notes
FROM c WHERE rk <= %d ORDER BY kind, res_method, rk", K_CHECK))
write.csv(s, file.path(OUT, "review_resolved_spotcheck.csv"), row.names = FALSE, na = "")
cat("spot-check rows:", nrow(s), "\n")
