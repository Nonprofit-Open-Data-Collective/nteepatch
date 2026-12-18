# 00_source_manifest.R
# Write sources/source_manifest.csv: one row per source file used by the pipeline, with its URL,
# local path, size, SHA-256 and the family's update policy. This is the reference that
# 01_fetch_sources.R compares fresh downloads against.
#
# Policies
#   frozen        the file never changes. Re-download only if missing; a different hash is an error.
#   append_only   existing files never change, but new vintages appear (a new month / year).
#   mutable       the same URL is overwritten in place. A different hash is expected; log it and rebuild.
#
#   Rscript scripts/00_source_manifest.R          # hash anything not yet hashed, rewrite manifest
suppressPackageStartupMessages(library(digest))
ROOT <- "D:/BMF_NTEE_AUDIT"
POLICY <- c(
  raw_nccs_legacy         = "frozen",       # NCCS legacy BMF extracts 1989-2022, no longer produced
  nccs_processed_legacy   = "frozen",       # NCCS processed versions of the legacy extracts
  raw_irs_monthly         = "append_only",  # NCCS archive of the IRS monthly EO BMF, one file per month
  nccs_processed_current  = "append_only",  # NCCS processed monthly IRS BMF
  efile_v3_1              = "append_only",  # NCCS e-file tables, one file per tax year (latest year still filling in)
  irs_current             = "mutable",      # IRS eo1-eo4.csv, overwritten monthly at the same URL
  unified                 = "mutable",      # NCCS reconciled (unified) BMF, same URL, rebuilt in place
  unified_geocoded        = "mutable",
  ntee_resolved_crosswalk = "mutable")
NOTE <- c(efile_v3_1 = "the latest tax year is still filling in; treat its file as mutable until two years have passed")

inv <- read.csv(file.path(ROOT, "inventory/source_inventory.csv"), colClasses = "character")
inv <- unique(inv[inv$http_status == "200", c("family", "vintage", "url")])
extra <- data.frame(family = "ntee_resolved_crosswalk", vintage = "",
  url = "https://nccsdata.s3.us-east-1.amazonaws.com/crosswalks/ntee-resolved/ntee_resolved_crosswalk.parquet")
ef <- list.files(file.path(ROOT, "data/efile_v3_1"), pattern = "parquet$")
efd <- data.frame(family = "efile_v3_1", vintage = sub(".*-([0-9]{4})\\.parquet$", "\\1", ef),
  url = paste0("https://nccs-efile.s3.us-east-1.amazonaws.com/public/efile_v3_1/", ef))
m <- rbind(inv, extra, efd)
m$rel <- file.path(m$family, basename(m$url))
m$local_file <- file.path(ROOT, "data", m$rel)

h <- read.table(file.path(ROOT, "inventory/sha256_all.txt"), col.names = c("sha256", "rel"), colClasses = "character")
h$rel <- sub("^\\*", "", h$rel)
m$sha256 <- h$sha256[match(m$rel, h$rel)]
todo <- which(is.na(m$sha256) & file.exists(m$local_file))
for (i in todo) m$sha256[i] <- digest(file = m$local_file[i], algo = "sha256")
if (length(todo)) cat("hashed", length(todo), "files not in inventory/sha256_all.txt\n")

m$bytes <- file.size(m$local_file)
m$retrieved <- format(as.Date(file.mtime(m$local_file)))
m$policy <- unname(POLICY[m$family]); m$note <- ifelse(is.na(NOTE[m$family]), "", NOTE[m$family])
m <- m[order(m$family, m$vintage, m$rel), c("family", "vintage", "policy", "url", "rel", "bytes", "sha256", "retrieved", "note")]
dir.create(file.path(ROOT, "sources"), showWarnings = FALSE)
write.csv(m, file.path(ROOT, "sources/source_manifest.csv"), row.names = FALSE, na = "")
# one hash for the whole manifest, quoted in releases so a data build can be tied to its inputs
mh <- digest(paste(m$rel, m$sha256, collapse = "\n"), algo = "sha256", serialize = FALSE)
writeLines(mh, file.path(ROOT, "sources/source_manifest.sha256"))
print(aggregate(cbind(files = 1, GB = bytes / 1e9) ~ family + policy, m, sum))
cat("manifest hash", mh, "\n")
