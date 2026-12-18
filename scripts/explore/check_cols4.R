suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb(), "D:/BMF_NTEE_AUDIT/bmf_ntee_audit.duckdb", read_only = TRUE)
print(dbListFields(con, "bmf_long")); dbDisconnect(con, shutdown = TRUE)
