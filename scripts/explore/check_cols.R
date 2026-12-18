suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb(), "D:/BMF_NTEE_AUDIT/bmf_ntee_audit.duckdb", read_only = TRUE)
print(dbGetQuery(con, "SELECT s.family, c.column_name_upper col, count(DISTINCT c.source_id) n_files
  FROM source_columns c JOIN sources s USING (source_id)
  WHERE s.family IN ('raw_irs_monthly','raw_nccs_legacy') AND regexp_matches(c.column_name_upper, 'GROUP|GEN|AFFIL|ACTIV|CONF|SRC|SORT|SEC_NAME|FOUND|RULE|RULING|STATUS|DEDUC|FILING|PF|CLASS|LEVEL')
  GROUP BY ALL ORDER BY 1, 3 DESC"), row.names = FALSE)
dbDisconnect(con, shutdown = TRUE)
