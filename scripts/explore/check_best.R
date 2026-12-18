suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb(), "D:/BMF_NTEE_AUDIT/bmf_ntee_audit.duckdb", read_only = TRUE)
q <- function(s) print(dbGetQuery(con, s), row.names = FALSE)
q("SELECT count(*) n, count(DISTINCT ein2) eins, count(*) FILTER (WHERE best_ntee IS NOT NULL AND (org_type IS NULL OR nteev2 IS NULL)) bad_type,
          count(*) FILTER (WHERE best_ntee IS NOT NULL AND NOT ntee_valid(best_ntee) AND best_ntee NOT LIKE '_00') not_in_lookup FROM ntee_best")
q("SELECT split_part(nteev2,'-',1) subsector, count(*) n FROM ntee_best GROUP BY 1 ORDER BY 2 DESC")
q("SELECT org_type, count(*) n FROM ntee_best GROUP BY 1 ORDER BY 2 DESC")
# agreement with NCCS published nteev2 (processed current 2026-07) for category 1 single-code orgs
q("SELECT b.category, count(*) n, round(100*avg((b.nteev2 = p.ntee_v2_orig)::INT),1) pct_eq_nccs
   FROM ntee_best b JOIN bmf_long p ON p.ein2 = b.ein2 AND p.source_id = 'nccs_processed_current_2026_07'
   WHERE b.nteev2 IS NOT NULL GROUP BY 1 ORDER BY 1")
set.seed(1)
q("SELECT ein2, category, nteev2, best_ntee_label, method, confidence, code_history FROM ntee_best USING SAMPLE 8 ROWS")
q("SELECT ein2, nteev2, best_ntee_label, method, confidence, flag_reason, code_history FROM ntee_best
   WHERE category LIKE '2%' AND conflict_class = 'conflict: different majors' USING SAMPLE 5 ROWS")
dbDisconnect(con, shutdown = TRUE)
