# 24_efile_programs.R: Form 990 Part III program service accomplishments (lines 4a-4c) per EIN.
# Source: NCCS efile v3.1 tables F9-P03-T00-PROGRAM-ONE/TWO/THREE (same bucket as the mission table).
# Keeps the latest tax year with any program text; programs ordered 4a, 4b, 4c with expense.
# Writes table efile_programs (ein2, prog_year, programs, n_prog, prog_exp_total).
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; EF <- file.path(ROOT, "data", "efile_v3_1")
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
on.exit(dbDisconnect(con, shutdown = TRUE))
part <- function(t, k) sprintf("
  SELECT EIN2 ein2, TAX_YEAR tax_year, RETURN_TIME_STAMP ts, %d line, trim(regexp_replace(F9_03_PROG_DESC, '\\s+', ' ', 'g')) txt,
         try_cast(F9_03_PROG_EXP AS DOUBLE) exp
  FROM read_parquet('%s/F9-P03-T00-PROGRAM-%s-*.parquet') WHERE nullif(trim(F9_03_PROG_DESC), '') IS NOT NULL", k, EF, t)
dbExecute(con, sprintf("
CREATE OR REPLACE TABLE efile_programs AS
WITH p AS (%s UNION ALL %s UNION ALL %s),
yr AS (SELECT ein2, max(tax_year) prog_year FROM p GROUP BY ein2),
-- one return per EIN-year (latest filed, e.g. amended)
ts AS (SELECT p.ein2, max(p.ts) ts FROM p JOIN yr ON p.ein2 = yr.ein2 AND p.tax_year = yr.prog_year GROUP BY p.ein2)
SELECT p.ein2, any_value(p.tax_year) prog_year,
  string_agg(CASE WHEN p.exp IS NOT NULL THEN format('[4{}] {} (expense ${:,})', chr(96 + p.line), p.txt, round(p.exp)::BIGINT)
                  ELSE format('[4{}] {}', chr(96 + p.line), p.txt) END, ' | ' ORDER BY p.line) programs,
  count(*) n_prog, sum(p.exp) prog_exp_total
FROM p JOIN ts ON p.ein2 = ts.ein2 AND p.ts = ts.ts
JOIN yr ON p.ein2 = yr.ein2 AND p.tax_year = yr.prog_year
GROUP BY p.ein2", part("ONE", 1), part("TWO", 2), part("THREE", 3)))
print(dbGetQuery(con, "SELECT count(*) eins, avg(n_prog) avg_prog, median(length(programs)) med_chars FROM efile_programs"))
