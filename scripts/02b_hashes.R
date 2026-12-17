# 02b_hashes.R
# Add sha256 + duplicate_of to `sources` from inventory/sha256_all.txt.
# A source whose file is byte-identical to an earlier vintage of the same family
# (e.g. the IRS had not refreshed the extract before NCCS's 1st-of-month pull)
# gets duplicate_of = the earliest source_id with that hash. Analyses drop them.
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
on.exit(dbDisconnect(con, shutdown = TRUE))

h <- read.table(file.path(ROOT, "inventory", "sha256_all.txt"), col.names = c("sha256", "rel"), colClasses = "character")
h$local_file <- file.path(ROOT, "data", sub("^\\*", "", h$rel))
dbWriteTable(con, "tmp_hash", h[, c("sha256", "local_file")], temporary = TRUE, overwrite = TRUE)
for (col in c("sha256 VARCHAR", "duplicate_of VARCHAR")) try(dbExecute(con, paste("ALTER TABLE sources ADD COLUMN", col)), silent = TRUE)
dbExecute(con, "UPDATE sources SET sha256 = t.sha256 FROM tmp_hash t WHERE sources.local_file = t.local_file")
dbExecute(con, "UPDATE sources SET duplicate_of = NULL")
dbExecute(con, "
UPDATE sources SET duplicate_of = d.first_id FROM (
  SELECT source_id, first_value(source_id) OVER (PARTITION BY family, sha256 ORDER BY vintage_ym, source_id) first_id
  FROM sources WHERE sha256 IS NOT NULL) d
WHERE sources.source_id = d.source_id AND d.first_id <> d.source_id")
print(dbGetQuery(con, "SELECT count(*) n_sources, count(sha256) n_hashed, count(duplicate_of) n_duplicates FROM sources"))
print(dbGetQuery(con, "SELECT source_id, duplicate_of FROM sources WHERE duplicate_of IS NOT NULL ORDER BY 1"))
