suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb())
for (t in c("F9-P03-T00-MISSION", "F9-P03-T02-PROGRAMS-EZ")) {
  f <- sprintf("D:/BMF_NTEE_AUDIT/data/efile_v3_1/%s-2022.parquet", t)
  cat("\n==", t, "\n"); print(dbGetQuery(con, sprintf("DESCRIBE SELECT * FROM read_parquet('%s')", f))[, 1:2])
  print(dbGetQuery(con, sprintf("SELECT count(*) n, count(DISTINCT EIN2) eins FROM read_parquet('%s')", f)))
}
dbDisconnect(con, shutdown = TRUE)
