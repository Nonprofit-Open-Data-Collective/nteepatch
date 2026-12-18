# 33_leftover_waves.R: inputs for the orgs W1-W3 could not code.
#   Rscript 33_leftover_waves.R
# After W1-W3, 1,762 orgs were still in the plan (output/review_plan/manifest.csv, waves W1-W3): almost all
# were rated "none" because their mission and programs say "N/A", "none" or "see Schedule O". Two more passes:
#   W5  orgs whose Schedule O (supplemental information) has lines about Part III, the mission or programs:
#       re-reviewed with that text added (brief G).
#   W6  everyone else: coded from the name, subsection and candidate codes only (brief H). Confidence is
#       capped at medium; the brief was tested against the conflict-pilot labels first (34_score_name_test.R).
# Schedule O is read remotely from the NCCS e-file bucket (SO-P00-T99-SUPPLEMENTAL-INFO-<year>.parquet),
# filtered to these EINs; the subset is saved to output/review_plan/schedule_o_leftovers.csv.
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; RP <- file.path(ROOT, "output/review_plan")
m <- read.csv(file.path(RP, "manifest.csv"), colClasses = "character")
left <- m[m$wave %in% c("W1", "W2", "W3"), ]
inp <- do.call(rbind, lapply(Sys.glob(file.path(RP, "W[123]/progs_batch_*.csv")), read.csv, colClasses = "character"))
inp <- inp[!duplicated(inp$ein2), ]
d <- merge(left[, c("ein2", "wave")], inp, by = "ein2", all.x = TRUE)
d[is.na(d)] <- ""
cat("leftover orgs", nrow(d), "| without an earlier input row", sum(d$org_name == ""), "\n")

# ---- Schedule O
so_file <- file.path(RP, "schedule_o_leftovers.csv")
if (!file.exists(so_file)) {
  con <- dbConnect(duckdb()); on.exit(dbDisconnect(con, shutdown = TRUE))
  dbExecute(con, "INSTALL httpfs; LOAD httpfs;"); dbWriteTable(con, "e", data.frame(ein2 = d$ein2))
  u <- sprintf("'https://nccs-efile.s3.us-east-1.amazonaws.com/public/efile_v3_1/SO-P00-T99-SUPPLEMENTAL-INFO-%d.parquet'", 2009:2025)
  so <- dbGetQuery(con, sprintf("SELECT EIN2 AS ein2, TAX_YEAR AS tax_year, SO_00_FORM_LINE_REFERENCE AS ref,
      SO_00_EXPLANATION_TEXT AS txt FROM read_parquet([%s], union_by_name = true) WHERE EIN2 IN (SELECT ein2 FROM e)",
      paste(u, collapse = ",")))
  write.csv(so, so_file, row.names = FALSE, na = "")
}
so <- read.csv(so_file, colClasses = "character"); so[is.na(so)] <- ""
so <- so[grepl("III|mission|program|purpose|activit", so$ref, ignore.case = TRUE) & nchar(trimws(so$txt)) > 3, ]
so <- so[order(so$ein2, -as.integer(so$tax_year)), ]
so <- so[!duplicated(paste(so$ein2, toupper(trimws(so$txt)))), ]
st <- tapply(seq_len(nrow(so)), so$ein2, function(i)
  substr(paste(sprintf("[%s %s] %s", so$tax_year[i], trimws(so$ref[i]), gsub("\\s+", " ", so$txt[i])), collapse = " | "), 1, 1200))
d$schedule_o <- ifelse(d$ein2 %in% names(st), st[d$ein2], "")
cat("with Schedule O program or mission text:", sum(d$schedule_o != ""), "\n")

# ---- write batches (400 rows, hash order as in 29)
d$h <- vapply(d$ein2, function(x) sum(utf8ToInt(paste0(x, "plan")) * seq_len(nchar(x) + 4)), 0)
wr <- function(x, wv, cols) {
  dir.create(file.path(RP, wv), showWarnings = FALSE)
  x <- x[order(x$h), ]; b <- (seq_len(nrow(x)) - 1) %/% 400 + 1
  for (k in unique(b)) write.csv(x[b == k, cols], sprintf("%s/%s/progs_batch_%03d.csv", RP, wv, k), row.names = FALSE, na = "")
  cat(wv, nrow(x), "orgs in", max(b), "batches\n") }
wr(d[d$schedule_o != "", ], "W5", c("ein2", "org_name", "subsection", "mission", "programs", "schedule_o", "candidate_list"))
wr(d[d$schedule_o == "", ], "W6", c("ein2", "org_name", "subsection", "mission", "programs", "candidate_list"))
file.copy(file.path(ROOT, "inst/prompts/G_schedule_o.md"), file.path(RP, "W5/REVIEW_BRIEF.md"), overwrite = TRUE)
file.copy(file.path(ROOT, "inst/prompts/H_name_only.md"), file.path(RP, "W6/REVIEW_BRIEF.md"), overwrite = TRUE)
