# 01_fetch_sources.R
# Fresh download of the pipeline's sources, checked against sources/source_manifest.csv.
#
#   Rscript scripts/01_fetch_sources.R check      # HEAD requests only: what is new or changed? (default)
#   Rscript scripts/01_fetch_sources.R download   # fetch missing, new and changed files, hash them, log
#
# What each policy means for a refresh (see 00_source_manifest.R):
#   frozen       NCCS legacy extracts (raw and processed). Downloaded only if missing locally.
#                A hash that differs from the manifest is an error: stop and investigate.
#   append_only  IRS monthly archive, NCCS processed monthly, e-file tax years. Old files are
#                not re-downloaded (except the latest e-file year, which still fills in); the
#                script probes for vintages newer than the manifest's latest and adds them.
#   mutable      IRS eo1-4, NCCS unified BMF, NTEE-resolved crosswalk. Same URL, new content.
#                The size and Last-Modified header are compared; on download the old copy is
#                kept as <file>.<retrieved date> and the new hash is logged.
# Every run writes sources/fetch_log/fetch_<date>_<mode>.csv (committed). After a download, rerun 00_source_manifest.R so the
# manifest (and its single manifest hash) describe the new inputs.
ROOT <- "D:/BMF_NTEE_AUDIT"
MODE <- if (length(commandArgs(TRUE))) commandArgs(TRUE)[1] else "check"
stopifnot(MODE %in% c("check", "download"))
suppressPackageStartupMessages(library(digest))
m <- read.csv(file.path(ROOT, "sources/source_manifest.csv"), colClasses = "character")
m$local_file <- file.path(ROOT, "data", m$rel)
today <- Sys.Date()

head_info <- function(url) {
  h <- tryCatch(curlGetHeaders(url, redirect = TRUE), error = function(e) NULL)
  if (is.null(h)) return(list(status = NA_integer_, bytes = NA_real_, modified = NA_character_))
  g <- function(k) { x <- grep(paste0("^", k, ":"), h, ignore.case = TRUE, value = TRUE); if (length(x)) trimws(sub("^[^:]+:", "", x[length(x)])) else NA }
  list(status = attr(h, "status"), bytes = as.numeric(g("content-length")), modified = g("last-modified"))
}

# ---- candidate new vintages for append-only families ----
months_after <- function(ym) {          # "2026-12" -> every month after it through the current month
  s <- seq(as.Date(paste0(ym, "-01")), as.Date(format(today, "%Y-%m-01")), by = "month")[-1]
  format(s, "%Y-%m")
}
lastv <- function(f) max(m$vintage[m$family == f])
new <- NULL
for (v in months_after(lastv("raw_irs_monthly")))
  new <- rbind(new, data.frame(family = "raw_irs_monthly", vintage = v, policy = "append_only",
    url = sprintf("https://nccsdata.s3.us-east-1.amazonaws.com/raw/bmf/%s-BMF.csv", v)))
for (v in months_after(lastv("nccs_processed_current"))) { u <- sub("-", "_", v)
  new <- rbind(new, data.frame(family = "nccs_processed_current", vintage = v, policy = "append_only",
    url = sprintf("https://nccsdata.s3.us-east-1.amazonaws.com/processed/bmf/%s/bmf_%s_processed.csv", u, u))) }
ey <- as.integer(lastv("efile_v3_1")); tabs <- unique(sub("-[0-9]{4}\\.parquet$", "", basename(m$url[m$family == "efile_v3_1"])))
for (y in seq(ey + 1, as.integer(format(today, "%Y")))) if (y > ey) for (t in tabs)
  new <- rbind(new, data.frame(family = "efile_v3_1", vintage = as.character(y), policy = "append_only",
    url = sprintf("https://nccs-efile.s3.us-east-1.amazonaws.com/public/efile_v3_1/%s-%d.parquet", t, y)))
if (!is.null(new)) { new$rel <- file.path(new$family, basename(new$url)); new$bytes <- ""; new$sha256 <- ""
  new$retrieved <- ""; new$note <- "new vintage"; new$local_file <- file.path(ROOT, "data", new$rel) }

# ---- which rows to look at ----
latest_efile <- m$family == "efile_v3_1" & m$vintage == lastv("efile_v3_1")
look <- m$policy == "mutable" | latest_efile | !file.exists(m$local_file)
todo <- rbind(m[look, ], new)
cat(MODE, ":", sum(look), "manifest files to check,", if (is.null(new)) 0 else nrow(new), "possible new vintages\n")

log <- data.frame(family = todo$family, vintage = todo$vintage, policy = todo$policy, rel = todo$rel,
  status = NA_character_, old_sha256 = todo$sha256, new_sha256 = NA_character_, bytes_manifest = todo$bytes,
  bytes_remote = NA_real_, remote_modified = NA_character_, checked = as.character(today))
for (i in seq_len(nrow(todo))) {
  hi <- head_info(todo$url[i]); log$bytes_remote[i] <- hi$bytes; log$remote_modified[i] <- hi$modified
  isnew <- todo$note[i] == "new vintage"
  if (is.na(hi$status) || hi$status != 200) { log$status[i] <- if (isnew) "not yet published" else "missing remote"; next }
  same_size <- !isnew && isTRUE(as.numeric(todo$bytes[i]) == hi$bytes)
  log$status[i] <- if (isnew) "new" else if (!file.exists(todo$local_file[i])) "missing local" else if (same_size) "same size" else "changed size"
  if (MODE == "check" || log$status[i] == "same size" && todo$policy[i] != "mutable") next
  f <- todo$local_file[i]; tmp <- paste0(f, ".part"); dir.create(dirname(f), FALSE, TRUE)
  ok <- tryCatch(download.file(todo$url[i], tmp, mode = "wb", quiet = TRUE, method = "libcurl") == 0, error = function(e) FALSE)
  if (!ok) { log$status[i] <- "download failed"; next }
  log$new_sha256[i] <- digest(file = tmp, algo = "sha256")
  if (!isnew && identical(log$new_sha256[i], todo$sha256[i])) { file.remove(tmp); log$status[i] <- "unchanged"; next }
  if (todo$policy[i] == "frozen" && nzchar(todo$sha256[i])) { log$status[i] <- "FROZEN FILE CHANGED: kept as .part, investigate"; next }
  if (file.exists(f)) file.rename(f, paste0(f, ".", todo$retrieved[i]))   # keep the superseded copy
  file.rename(tmp, f); log$status[i] <- if (isnew) "added" else "replaced"
}
dir.create(file.path(ROOT, "sources/fetch_log"), FALSE, TRUE)
out <- file.path(ROOT, "sources/fetch_log", sprintf("fetch_%s_%s.csv", today, MODE))
write.csv(log, out, row.names = FALSE, na = "")
print(table(log$family, log$status))
cat("wrote", out, "\n")
if (MODE == "download" && any(log$status %in% c("added", "replaced"))) cat("Next: rerun 00_source_manifest.R, then the pipeline from 02_load_sources.R.\n")
