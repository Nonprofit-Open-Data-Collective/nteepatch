# 15_ruling_year.R
# Ruling-date history by EIN across every raw BMF file (legacy RULEDATE, IRS RULING, both YYYYMM).
# The IRS updates the ruling date when it reviews a file, so the earliest value is the best
# estimate of the original ruling: ruling_year = min(). The full history is kept so it can be
# audited against the NCCS unified BMF's ruling_date.
# Tables: ruling_obs (EIN x file), ruling_ein (one row per EIN). Outputs: output/29_*.csv
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output")
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
on.exit(dbDisconnect(con, shutdown = TRUE))
dbExecute(con, sprintf("SET temp_directory='%s'", file.path(ROOT, "tmp"))); dbExecute(con, "SET memory_limit='24GB'")
run <- function(name, sql) {
  d <- dbGetQuery(con, sql); write.csv(d, file.path(OUT, paste0(name, ".csv")), row.names = FALSE, na = "")
  cat(sprintf("\n## %s (%d rows)\n", name, nrow(d))); print(utils::head(d, 30), row.names = FALSE); invisible(d)
}

sc <- dbGetQuery(con, "
  SELECT c.source_id, s.family, s.vintage_ym, c.column_name, c.column_name_upper
  FROM source_columns c JOIN sources s USING (source_id)
  WHERE s.family IN ('raw_nccs_legacy','raw_irs_monthly','unified') AND s.duplicate_of IS NULL
    AND c.column_name_upper IN ('EIN','RULEDATE','RULING','RULING_DATE_YM_STR')")
parts <- c()
for (s in unique(sc$source_id)) {
  d <- sc[sc$source_id == s, ]; col <- function(u) d$column_name[d$column_name_upper %in% u][1]
  e <- col("EIN"); r <- col(c("RULEDATE", "RULING", "RULING_DATE_YM_STR"))
  if (is.na(e) || is.na(r)) { cat("skip", s, "(no EIN or ruling column)\n"); next }
  parts <- c(parts, sprintf("SELECT ein2(\"%s\") AS ein2, '%s' AS source_id, '%s' AS family, '%s' AS vintage_ym, \"%s\" AS ruling_raw FROM src.\"%s\"",
                            e, s, d$family[1], d$vintage_ym[1], r, s))
}
cat(length(parts), "source files\n")
dbExecute(con, sprintf("
CREATE OR REPLACE TABLE ruling_obs AS
WITH u AS (%s),
c AS (SELECT *, regexp_replace(coalesce(ruling_raw,''), '[^0-9]', '', 'g') d FROM u WHERE ein2 IS NOT NULL)
SELECT ein2, source_id, family, vintage_ym, ruling_raw,
  CASE WHEN length(d) >= 6 AND TRY_CAST(substr(d,1,4) AS INT) BETWEEN 1800 AND 2030
            AND TRY_CAST(substr(d,5,2) AS INT) BETWEEN 0 AND 12 THEN substr(d,1,6) END ruling_ym
FROM c", paste(parts, collapse = "\nUNION ALL ")))
dbExecute(con, "ALTER TABLE ruling_obs ADD COLUMN ruling_year INTEGER")
dbExecute(con, "UPDATE ruling_obs SET ruling_year = TRY_CAST(substr(ruling_ym,1,4) AS INT)")

# one row per EIN from raw files (unified kept separate for the audit)
dbExecute(con, "
CREATE OR REPLACE TABLE ruling_ein AS
WITH r AS (SELECT * FROM ruling_obs WHERE family <> 'unified'),
v AS (SELECT ein2, substr(vintage_ym,1,4)::INT vy, mode(ruling_ym) ym FROM r WHERE ruling_ym IS NOT NULL GROUP BY ALL),
i AS (SELECT *, row_number() OVER (PARTITION BY ein2 ORDER BY vy) - row_number() OVER (PARTITION BY ein2, ym ORDER BY vy) isl FROM v),
s AS (SELECT ein2, string_agg(ym || '{' || f || CASE WHEN l > f THEN '-' || l ELSE '' END || '}', ';;' ORDER BY f) ruling_seq,
             count(*) - 1 n_ruling_changes
      FROM (SELECT ein2, ym, min(vy) f, max(vy) l FROM i GROUP BY ein2, ym, isl) GROUP BY ein2),
a AS (SELECT ein2,
        min(ruling_ym) ruling_ym_min, max(ruling_ym) ruling_ym_max,
        arg_max(ruling_ym, vintage_ym) FILTER (WHERE ruling_ym IS NOT NULL) ruling_ym_latest,
        arg_min(ruling_ym, vintage_ym) FILTER (WHERE ruling_ym IS NOT NULL) ruling_ym_first_seen,
        count(DISTINCT ruling_ym) n_distinct_ym, count(DISTINCT ruling_year) n_distinct_year,
        min(vintage_ym) first_vintage, max(vintage_ym) last_vintage,
        count(*) n_files, count(*) FILTER (WHERE ruling_ym IS NULL) n_files_missing_ruling
      FROM r GROUP BY ein2)
SELECT a.*, TRY_CAST(substr(ruling_ym_min,1,4) AS INT) ruling_year, s.ruling_seq, s.n_ruling_changes
FROM a LEFT JOIN s USING (ein2)")

run("29a_ruling_changes", "
SELECT n_distinct_year, count(*) n_eins, round(100*count(*)/sum(count(*)) OVER (),2) pct FROM ruling_ein GROUP BY 1 ORDER BY 1")
run("29b_ruling_shift_size", "
SELECT CASE WHEN d = 0 THEN '0' WHEN d <= 1 THEN '1' WHEN d <= 5 THEN '2-5' WHEN d <= 10 THEN '6-10' WHEN d <= 25 THEN '11-25' ELSE '26+' END years_min_to_latest,
  count(*) n_eins
FROM (SELECT TRY_CAST(substr(ruling_ym_latest,1,4) AS INT) - ruling_year d FROM ruling_ein WHERE ruling_year IS NOT NULL) GROUP BY 1 ORDER BY min(d)")
run("29c_ruling_examples", "
SELECT ein2, ruling_ym_min, ruling_ym_latest, n_distinct_ym, ruling_seq FROM ruling_ein
WHERE n_distinct_year >= 3 ORDER BY hash(ein2) LIMIT 25")
# audit vs NCCS unified BMF
run("29d_unified_vs_ruling_min", "
WITH u AS (SELECT ein2, any_value(ruling_ym) u_ym FROM ruling_obs WHERE family = 'unified' GROUP BY ein2)
SELECT CASE WHEN u.u_ym IS NULL AND r.ruling_ym_min IS NULL THEN 'both missing'
            WHEN u.u_ym IS NULL THEN 'unified missing'
            WHEN r.ein2 IS NULL OR r.ruling_ym_min IS NULL THEN 'raw missing'
            WHEN u.u_ym = r.ruling_ym_min THEN 'unified = min'
            WHEN u.u_ym = r.ruling_ym_latest THEN 'unified = latest (not min)'
            WHEN substr(u.u_ym,1,4)::INT = r.ruling_year THEN 'same year, different month'
            ELSE 'other' END comparison,
  count(*) n_eins, round(100*count(*)/sum(count(*)) OVER (),2) pct,
  round(median(TRY_CAST(substr(u.u_ym,1,4) AS INT) - r.ruling_year),1) median_year_diff
FROM u LEFT JOIN ruling_ein r USING (ein2) GROUP BY 1 ORDER BY 2 DESC")
run("29e_unified_vs_min_examples", "
WITH u AS (SELECT ein2, any_value(ruling_ym) u_ym FROM ruling_obs WHERE family = 'unified' GROUP BY ein2)
SELECT u.ein2, u.u_ym unified_ruling, r.ruling_ym_min, r.ruling_ym_latest, r.ruling_seq
FROM u JOIN ruling_ein r USING (ein2)
WHERE u.u_ym <> r.ruling_ym_min ORDER BY hash(u.ein2) LIMIT 25")
cat("\nDone.\n")
