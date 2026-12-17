suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb(), "D:/BMF_NTEE_AUDIT/bmf_ntee_audit.duckdb", read_only = TRUE)
print(dbGetQuery(con, "SELECT has_mission, confidence, CASE WHEN method LIKE 'hybrid%' THEN 'hybrid: '||conflict_class WHEN method LIKE 'mission review, uncoded%' THEN 'cat3 review' ELSE 'other' END grp,
  count(*) n FROM ntee_best WHERE category LIKE '2%' GROUP BY ALL ORDER BY has_mission DESC, n DESC"), row.names = FALSE)
dbDisconnect(con, shutdown = TRUE)
