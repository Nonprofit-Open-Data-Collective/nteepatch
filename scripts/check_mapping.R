suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb(), "D:/BMF_NTEE_AUDIT/bmf_ntee_audit.duckdb", read_only = TRUE)
print(dbGetQuery(con, "SELECT field, string_agg(DISTINCT source_column, ' | ') cols, count(*) FILTER (WHERE source_column IS NULL) n_unmapped
  FROM bmf_long_mapping m JOIN sources s USING (source_id) WHERE s.family='raw_nccs_legacy' GROUP BY 1 ORDER BY 1"))
print(dbGetQuery(con, "SELECT family, count(*) n, count(ein2) n_ein, round(100*avg((ntee_nccs_cc IS NULL)::INT),2) miss_cc,
  round(100*avg((ntee_nccs_final IS NULL)::INT),2) miss_final, round(100*avg((ntee_irs IS NULL)::INT),2) miss_irs,
  round(100*avg((ntee_nccs_cc_orig IS NOT NULL OR ntee_irs_orig IS NOT NULL)::INT),2) has_orig
  FROM bmf_long GROUP BY 1 ORDER BY 1"))
dbDisconnect(con, shutdown = TRUE)
