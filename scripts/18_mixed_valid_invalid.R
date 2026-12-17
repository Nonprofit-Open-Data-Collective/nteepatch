# Orgs with valid AND invalid/ambiguous codes: does using only the valid codes give the same
# answer as resolving the invalid code? What is lost (e.g. specialty org type)?
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb(), "D:/BMF_NTEE_AUDIT/bmf_ntee_audit.duckdb", read_only = TRUE)
q <- function(s) dbGetQuery(con, s)
r <- q("
WITH inv AS (   -- latest invalid/ambiguous code per EIN, with how persistent and how recent it is
  SELECT ein2, arg_max(code, vintage_ym) inv_code, arg_max(kind, vintage_ym) inv_kind,
         count(DISTINCT substr(vintage_ym,1,4)) inv_years, max(vintage_ym) inv_last
  FROM rc_obs WHERE kind NOT IN ('valid3','valid3mod','five','missing') GROUP BY ein2),
val AS (SELECT ein2, max(vintage_ym) val_last FROM rc_obs WHERE kind IN ('valid3','valid3mod','five') GROUP BY ein2),
m AS (
  SELECT i.*, v.val_last, a.r_mode, a.mode_share, a.r_stable_recent,
    CASE WHEN a.mode_share >= 0.8 THEN a.r_mode ELSE a.r_stable_recent END valid_only,
    b.best_guess inv_resolved, b.best_basis, b.best_confidence
  FROM inv i JOIN val v USING (ein2) JOIN adj_ein a USING (ein2) LEFT JOIN ein_bundle b USING (ein2))
SELECT inv_kind,
  CASE WHEN inv_years = 1 THEN 'one-year blip' ELSE 'persistent (2+ yrs)' END persistence,
  CASE WHEN inv_last > val_last THEN 'invalid is latest' ELSE 'valid is latest' END recency,
  count(*) n,
  round(100*avg((substr(valid_only,1,3) = substr(inv_resolved,1,3))::INT),1) pct_same_code,
  round(100*avg((substr(valid_only,1,1) = substr(inv_resolved,1,1))::INT),1) pct_same_major,
  round(100*avg((inv_kind = 'spec4' AND d23(inv_code) BETWEEN 1 AND 19)::INT),1) pct_loses_specialty_type
FROM m GROUP BY ALL ORDER BY n DESC")
print(r, row.names = FALSE)
cat("\ntotal:", sum(r$n), "\n")
write.csv(r, "D:/BMF_NTEE_AUDIT/output/31_mixed_valid_invalid.csv", row.names = FALSE)
dbDisconnect(con, shutdown = TRUE)
