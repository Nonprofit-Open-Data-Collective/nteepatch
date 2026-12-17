# 16_adjudicate_conflicts.R
# Orgs whose history holds more than one VALID field code (conflicts). Candidate rules are
# computed per EIN, and a stratified sample is exported for blind mission review so each rule
# can be scored.
#   field per org-year: one code per year (legacy NTEECC, 4-char specialty via same-row
#   NTEEFINAL, else padded and validated; IRS NTEE_CD), mapped to the 3-char field (common codes -> x00), Z99 dropped.
# Rules: mode | recent | stable_recent (latest run >= 3 yrs, else mode) | mode_last10 | longest_run
# Tables: adj_years, adj_ein. Output: output/adjudication/sample_input.csv
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output/adjudication"); dir.create(OUT, showWarnings = FALSE, recursive = TRUE)
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
on.exit(dbDisconnect(con, shutdown = TRUE))
dbExecute(con, sprintf("SET temp_directory='%s'", file.path(ROOT, "tmp"))); dbExecute(con, "SET memory_limit='24GB'")
x <- function(s) invisible(dbExecute(con, s)); q <- function(s) dbGetQuery(con, s)

x("CREATE OR REPLACE MACRO as_field(c) AS (CASE WHEN is_spec(c) THEN substr(c,1,1) || '00' ELSE substr(c,1,3) END)")
x("
CREATE OR REPLACE TABLE adj_years AS
WITH f AS (
  SELECT ein2, substr(vintage_ym,1,4)::INT yr, src,
    CASE WHEN kind IN ('valid3','valid3mod') THEN as_field(code)
         WHEN kind = 'spec4' AND length(final) = 5 AND final LIKE code || '%' AND ntee_valid(spec_field(final)) THEN spec_field(final)
         -- 4-char specialty without a same-row NTEEFINAL (IRS era): padded field if it is a valid code
         WHEN kind = 'spec4' AND ntee_valid(spec_field(code)) AND NOT is_spec(spec_field(code)) THEN spec_field(code)
         WHEN kind = 'five' AND is_spec(code) AND ntee_valid(spec_field(code)) THEN spec_field(code)
         WHEN kind = 'five' AND ntee_valid(substr(code,1,3)) THEN as_field(substr(code,1,3)) END fld
  FROM rc_obs)
SELECT ein2, yr, mode(fld) fld, any_value(src) src FROM f WHERE fld IS NOT NULL AND fld <> 'Z99' GROUP BY ein2, yr")

x("
CREATE OR REPLACE TABLE adj_ein AS
WITH c AS (SELECT ein2, fld, count(*) n, min(yr) f, max(yr) l FROM adj_years GROUP BY ALL),
t AS (SELECT ein2, count(*) n_fields, count(DISTINCT substr(fld,1,1)) n_majors, sum(n) n_years, max(yr_last) last_year FROM
        (SELECT c.*, l yr_last FROM c) GROUP BY ein2),
r AS (SELECT *, yr - row_number() OVER (PARTITION BY ein2, fld ORDER BY yr) isl FROM adj_years),
runs AS (SELECT ein2, fld, min(yr) f, max(yr) l, count(*) len FROM r GROUP BY ein2, fld, isl),
last_run AS (SELECT DISTINCT ON (ein2) ein2, fld, len FROM runs ORDER BY ein2, l DESC),
longest AS (SELECT DISTINCT ON (ein2) ein2, fld FROM runs ORDER BY ein2, len DESC, l DESC),
m AS (SELECT DISTINCT ON (ein2) ein2, fld, n FROM c ORDER BY ein2, n DESC, l DESC),
m10 AS (SELECT DISTINCT ON (y.ein2) y.ein2, y.fld FROM (
          SELECT a.ein2, a.fld, count(*) n, max(a.yr) l FROM adj_years a JOIN t USING (ein2) WHERE a.yr > t.last_year - 10 GROUP BY ALL) y
        ORDER BY y.ein2, y.n DESC, y.l DESC),
s AS (SELECT ein2, string_agg(fld || '{' || f || CASE WHEN l > f THEN '-' || l ELSE '' END || '}', ';;' ORDER BY f) seq FROM runs GROUP BY ein2),
cand AS (SELECT ein2, string_agg(fld, ';' ORDER BY fld) candidates FROM c GROUP BY ein2)
SELECT t.ein2, t.n_fields, t.n_majors, t.n_years, t.last_year,
  CASE WHEN t.n_fields = 1 THEN 'single' WHEN t.n_majors = 1 THEN 'conflict: same major' ELSE 'conflict: different majors' END conflict_class,
  m.fld r_mode, round(m.n / t.n_years, 2) mode_share, lr.fld r_recent, lr.len recent_run_len,
  CASE WHEN lr.len >= 3 THEN lr.fld ELSE m.fld END r_stable_recent,
  m10.fld r_mode_last10, lg.fld r_longest_run, s.seq, cand.candidates
FROM t JOIN m USING (ein2) JOIN last_run lr USING (ein2) JOIN longest lg USING (ein2) JOIN m10 USING (ein2) JOIN s USING (ein2) JOIN cand USING (ein2)")
x("ALTER TABLE adj_ein ADD COLUMN n_rule_answers INTEGER")
x("UPDATE adj_ein SET n_rule_answers = length(list_distinct([r_mode, r_recent, r_stable_recent, r_mode_last10, r_longest_run]))")

print(q("SELECT conflict_class, count(*) n, round(100*count(*)/sum(count(*)) OVER (),1) pct FROM adj_ein GROUP BY 1 ORDER BY 2 DESC"))
print(q("SELECT conflict_class, n_rule_answers, count(*) n FROM adj_ein WHERE conflict_class <> 'single' GROUP BY ALL ORDER BY 1, 2"))

# stratified sample of conflicted EINs with a mission: 4 strata x 75 (drawn once; reviewed labels key on it)
if (nrow(q("SELECT 1 FROM information_schema.tables WHERE table_name = 'adj_sample'"))) { cat('adj_sample exists; not redrawn\n'); quit(save = 'no') }
smp <- q("
WITH c AS (
  SELECT a.*, m.mission, m.mission_year, n.org_name, n.subsection,
    (r_mode = r_recent) mode_eq_recent,
    row_number() OVER (PARTITION BY conflict_class, (r_mode = r_recent) ORDER BY hash(a.ein2 || 'adj')) rk
  FROM adj_ein a JOIN efile_mission m USING (ein2)
  LEFT JOIN (SELECT ein2, arg_max(org_name, vintage_ym) org_name, arg_max(subsection, vintage_ym) subsection
             FROM bmf_long WHERE family = 'raw_irs_monthly' AND vintage_ym = '2026-12' GROUP BY ein2) n USING (ein2)
  WHERE a.conflict_class <> 'single' AND length(m.mission) >= 40)
SELECT * EXCLUDE (rk) FROM c WHERE rk <= 75")
dbWriteTable(con, "adj_sample", smp, overwrite = TRUE)
# blind input for the reviewer: candidates shuffled, with definitions, no years or counts
defs <- read.csv(file.path(ROOT, "reference/lookups/ntee_code.csv"), colClasses = "character")
d <- setNames(defs$ntee_code_definition, defs$ntee_code)
set.seed(20261216)
smp$candidate_list <- vapply(strsplit(smp$candidates, ";"), function(v) {
  v <- sample(v); paste(sprintf("%s {%s}", v, ifelse(is.na(d[v]), "major group, field unspecified", d[v])), collapse = " ;; ") }, "")
blind <- smp[, c("ein2", "org_name", "subsection", "mission", "candidate_list")]
blind$best <- NA; blind$acceptable <- NA; blind$none_fit_alternative <- NA; blind$confidence <- NA; blind$notes <- NA
write.csv(blind, file.path(OUT, "sample_input.csv"), row.names = FALSE, na = "")
cat("sample:", nrow(blind), "\n"); print(table(smp$conflict_class, smp$mode_eq_recent))
