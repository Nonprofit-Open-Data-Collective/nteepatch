# 02_load_sources.R
# Load every downloaded BMF source file into its own DuckDB table (schema `src`),
# exactly as published: all columns as VARCHAR, original column names kept.
# Builds two registry tables:
#   sources        - one row per source file (source_id, family, vintage, url, bytes, rows, rejects)
#   source_columns - every column of every source table, with ordinal position
# Idempotent: tables already loaded are skipped. Only files whose size matches
# the inventory (i.e., fully downloaded) are loaded.
#
# Run:  Rscript D:/BMF_NTEE_AUDIT/scripts/02_load_sources.R

suppressPackageStartupMessages({ library(DBI); library(duckdb) })

ROOT <- "D:/BMF_NTEE_AUDIT"
DB   <- file.path(ROOT, "bmf_ntee_audit.duckdb")
LOG  <- file.path(ROOT, "logs", "load_sources.log")
logf <- function(...) { msg <- paste0(format(Sys.time(), "%H:%M:%S "), sprintf(...)); cat(msg, "\n"); cat(msg, "\n", file = LOG, append = TRUE) }

con <- dbConnect(duckdb(), DB)
on.exit(dbDisconnect(con, shutdown = TRUE))
dbExecute(con, sprintf("SET temp_directory='%s'", file.path(ROOT, "tmp")))
dbExecute(con, "SET memory_limit='24GB'")
dbExecute(con, "SET preserve_insertion_order=false")
dbExecute(con, "CREATE SCHEMA IF NOT EXISTS src")

# ---- source registry ------------------------------------------------------
inv <- read.csv(file.path(ROOT, "inventory", "source_inventory.csv"), colClasses = "character")
inv <- inv[inv$http_status == "200", ]
extra <- data.frame(
  family = c("ntee_resolved_crosswalk"), vintage = "2026-09", http_status = "200", bytes = NA,
  url = "https://nccsdata.s3.us-east-1.amazonaws.com/crosswalks/ntee-resolved/ntee_resolved_crosswalk.parquet")
inv <- rbind(inv, extra)
inv$file <- file.path(ROOT, "data", inv$family, basename(inv$url))

make_id <- function(family, vintage, url) {
  base <- tools::file_path_sans_ext(basename(url))
  id <- if (family == "irs_current") paste0("irs_current_", base)          # eo1..eo4
        else if (family %in% c("unified", "unified_geocoded", "ntee_resolved_crosswalk")) family
        else paste0(family, "_", gsub("-", "_", vintage))
  tolower(id)
}
inv$source_id <- mapply(make_id, inv$family, inv$vintage, inv$url)
# vintage for current IRS extract = date downloaded (the IRS file has no date)
inv$vintage[inv$family == "irs_current"] <- "2026-12"
inv$vintage[inv$family %in% c("unified", "unified_geocoded")] <- "2026-09"
stopifnot(!anyDuplicated(inv$source_id))

dbExecute(con, "CREATE TABLE IF NOT EXISTS sources (
  source_id VARCHAR PRIMARY KEY, family VARCHAR, vintage_ym VARCHAR, url VARCHAR, local_file VARCHAR,
  bytes BIGINT, n_rows BIGINT, n_cols INTEGER, n_rejects BIGINT, read_options VARCHAR, loaded_at TIMESTAMP)")
dbExecute(con, "CREATE TABLE IF NOT EXISTS source_columns (
  source_id VARCHAR, ordinal INTEGER, column_name VARCHAR, column_name_upper VARCHAR)")

loaded <- dbGetQuery(con, "SELECT source_id FROM sources")$source_id
q <- function(x) gsub("'", "''", x)

load_one <- function(r) {
  tbl <- sprintf('src."%s"', r$source_id)
  if (grepl("\\.parquet$", r$file)) {
    dbExecute(con, sprintf("CREATE OR REPLACE TABLE %s AS SELECT * FROM read_parquet('%s')", tbl, q(r$file)))
    return(list(opts = "parquet", rejects = 0))
  }
  base <- "header=true, all_varchar=true, max_line_size=10000000"
  attempts <- list(
    list(opts = base, rej = FALSE),
    list(opts = paste(base, ", encoding='latin-1'"), rej = FALSE),
    list(opts = paste(base, ", encoding='latin-1', strict_mode=false, null_padding=true, ignore_errors=true, store_rejects=true"), rej = TRUE))
  for (a in attempts) {
    ok <- tryCatch({
      dbExecute(con, sprintf("CREATE OR REPLACE TABLE %s AS SELECT * FROM read_csv('%s', %s)", tbl, q(r$file), a$opts))
      TRUE
    }, error = function(e) { logf("  read failed [%s]: %s", a$opts, substr(conditionMessage(e), 1, 300)); FALSE })
    if (ok) {
      rej <- if (a$rej) dbGetQuery(con, "SELECT count(*) n FROM reject_errors")$n else 0
      return(list(opts = a$opts, rejects = rej))
    }
  }
  stop("all read attempts failed")
}

todo <- inv[!inv$source_id %in% loaded, ]
logf("%d sources in inventory, %d already loaded, %d to try", nrow(inv), length(loaded), nrow(todo))
for (i in seq_len(nrow(todo))) {
  r <- todo[i, ]
  if (!file.exists(r$file)) { logf("SKIP (not downloaded) %s", r$source_id); next }
  sz <- file.size(r$file)
  if (!is.na(r$bytes) && nzchar(r$bytes) && sz != as.numeric(r$bytes)) { logf("SKIP (incomplete %s/%s) %s", sz, r$bytes, r$source_id); next }
  t0 <- Sys.time()
  res <- tryCatch(load_one(r), error = function(e) { logf("FAIL %s: %s", r$source_id, conditionMessage(e)); NULL })
  if (is.null(res)) next
  cols <- dbGetQuery(con, sprintf("SELECT column_name, ordinal_position FROM information_schema.columns
                                   WHERE table_schema='src' AND table_name='%s' ORDER BY ordinal_position", r$source_id))
  n <- dbGetQuery(con, sprintf('SELECT count(*) n FROM src."%s"', r$source_id))$n
  dbExecute(con, "DELETE FROM source_columns WHERE source_id = ?", params = list(r$source_id))
  dbAppendTable(con, "source_columns", data.frame(source_id = r$source_id, ordinal = cols$ordinal_position,
                                                  column_name = cols$column_name, column_name_upper = toupper(cols$column_name)))
  dbExecute(con, "INSERT OR REPLACE INTO sources VALUES (?,?,?,?,?,?,?,?,?,?, now())",
            params = list(r$source_id, r$family, r$vintage, r$url, r$file, sz, n, nrow(cols), res$rejects, res$opts))
  logf("OK %-40s rows=%d cols=%d rejects=%d (%.0fs)", r$source_id, n, nrow(cols), res$rejects,
       as.numeric(difftime(Sys.time(), t0, units = "secs")))
}
logf("done: %d sources loaded", dbGetQuery(con, "SELECT count(*) n FROM sources")$n)
