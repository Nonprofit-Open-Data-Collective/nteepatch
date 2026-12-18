# 29_review_plan.R: batch plan for the remaining category 2 and 3 orgs that have text to review.
#   Rscript 29_review_plan.R          -> manifest + summary (output/review_plan/)
#   Rscript 29_review_plan.R W1 3     -> also writes input files for wave W1, batches 1-3
# Waves, in order of expected gain per reviewed row:
#   W0 calibration: rerun the 800 programs-test orgs with a cheaper model; compare with the arbiter-resolved answers
#   W1 conflicts across major groups, low confidence, with text   (hybrid ~57% acceptable in the pilot)
#   W2 conflicts across major groups, medium confidence, with text (hybrid ~62%)
#   W3 re-reviews with program text: orgs coded from mission only at medium/low (category 3 review), the 290 still
#      uncoded, and weaker invalid-code fixes (padding only, code crosswalk medium, group siblings) that have text
#   W4 no usable text: no mission or programs, or text that W1-W3, W5 (Schedule O) and W6 (name) all found
#      uninformative (scripts/33); keep the rule-based code, re-check when new filings arrive
# Excludes orgs already reviewed (output/adjudication/reviewed_cat2.csv). Batches are 400 rows in hash order.
# Each row carries mission and, where present, program text; reviewers use REVIEW_BRIEF_progs.md.
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output/review_plan"); dir.create(OUT, showWarnings = FALSE)
args <- commandArgs(trailingOnly = TRUE); BATCH <- 400
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"), read_only = TRUE)
on.exit(dbDisconnect(con, shutdown = TRUE))
q <- function(s) dbGetQuery(con, s)
exhausted <- unlist(lapply(Sys.glob(file.path(OUT, "W[56]/reviewed_progs_batch_*.csv")), function(f) {
  r <- read.csv(f, colClasses = "character"); r$ein2[tolower(trimws(r$confidence)) == "none"] }))
dbWriteTable(con, "exhausted", data.frame(ein2 = as.character(exhausted)), temporary = TRUE, overwrite = TRUE)
m <- q(sprintf("
WITH b AS (
  SELECT b.ein2, b.category, b.confidence, b.method, b.conflict_class, b.candidates, b.best_ntee,
    m.ein2 IS NOT NULL has_mission, p.ein2 IS NOT NULL has_programs
  FROM ntee_best b LEFT JOIN efile_mission m USING (ein2) LEFT JOIN efile_programs p USING (ein2)
  WHERE b.ein2 NOT IN (SELECT ein2 FROM read_csv('%s/output/adjudication/reviewed_cat2.csv', all_varchar = true)))
SELECT *, hash(ein2 || 'plan') h, CASE
    WHEN ein2 IN (SELECT ein2 FROM exhausted) THEN 'W4'
    WHEN category LIKE '2%%' AND conflict_class = 'conflict: different majors' AND (has_mission OR has_programs)
      THEN CASE confidence WHEN 'low' THEN 'W1' ELSE 'W2' END
    WHEN category LIKE '3%%' AND has_programs THEN 'W3'
    WHEN category LIKE '2%%' AND method LIKE 'mission review, uncoded org%%' AND has_programs THEN 'W3'
    WHEN category LIKE '2%%' AND conflict_class IS DISTINCT FROM 'conflict: different majors'
         AND method NOT LIKE 'mission review, uncoded org%%' AND (has_mission OR has_programs) THEN 'W3'
    WHEN category LIKE '2%%' OR category LIKE '3%%' OR category LIKE '4%%' THEN 'W4'
  END wave
FROM b WHERE category NOT LIKE '1%%'", ROOT))
m <- m[order(m$wave, m$h), ]
m$batch <- NA_integer_
for (wv in c("W1", "W2", "W3")) { i <- which(m$wave == wv); m$batch[i] <- (seq_along(i) - 1) %/% BATCH + 1 }
write.csv(m[, c("ein2", "wave", "batch", "category", "confidence", "has_mission", "has_programs")],
          file.path(OUT, "manifest.csv"), row.names = FALSE, na = "")
s <- aggregate(cbind(n_eins = 1, with_programs = has_programs) ~ wave, m, sum)
s$batches <- ifelse(s$wave %in% c("W1", "W2", "W3"), ceiling(s$n_eins / BATCH), 0)
# reviewer tokens per row from this session's runs: mission only ~450, mission + programs ~660 (Sonnet)
s$est_sonnet_tokens_M <- round((s$with_programs * 660 + (s$n_eins - s$with_programs) * 450) / 1e6 * (s$batches > 0), 1)
print(s, row.names = FALSE); write.csv(s, file.path(OUT, "plan_summary.csv"), row.names = FALSE)

# ---- write inputs for one wave
if (length(args) >= 1) {
  wv <- args[1]; nb <- if (length(args) >= 2) as.integer(args[2]) else max(m$batch[m$wave == wv], na.rm = TRUE)
  sel <- m[m$wave == wv & !is.na(m$batch) & m$batch <= nb, ]
  dbWriteTable(con, "tmp_sel", sel[, c("ein2", "batch")], temporary = TRUE, overwrite = TRUE)
  d <- q("SELECT t.ein2, t.batch, n.org_name, n.subsection, mi.mission, p.programs, b.candidates
          FROM tmp_sel t JOIN ntee_best b USING (ein2) LEFT JOIN efile_mission mi USING (ein2) LEFT JOIN efile_programs p USING (ein2)
          LEFT JOIN (SELECT l.ein2, arg_max(l.org_name, l.vintage_ym) org_name, arg_max(l.subsection, l.vintage_ym) subsection
                     FROM bmf_long l WHERE l.ein2 IN (SELECT ein2 FROM tmp_sel) GROUP BY l.ein2) n USING (ein2)")
  defs <- read.csv(file.path(ROOT, "reference/lookups/ntee_code.csv"), colClasses = "character")
  dd <- setNames(defs$ntee_code_definition, defs$ntee_code)
  set.seed(29)
  d$candidate_list <- vapply(strsplit(ifelse(is.na(d$candidates), "", d$candidates), ";"), function(v) {
    if (!length(v)) return("")
    v <- sample(v); paste(sprintf("%s {%s}", v, ifelse(is.na(dd[v]), "major group, field unspecified", dd[v])), collapse = " ;; ") }, "")
  d$mission <- substr(gsub("\\s+", " ", ifelse(is.na(d$mission), "", d$mission)), 1, 600)
  d$programs <- substr(ifelse(is.na(d$programs), "", d$programs), 1, 900)
  dir.create(file.path(OUT, wv), showWarnings = FALSE)
  for (b in sort(unique(d$batch))) write.csv(d[d$batch == b, c("ein2", "org_name", "subsection", "mission", "programs", "candidate_list")],
                                            sprintf("%s/%s/progs_batch_%03d.csv", OUT, wv, b), row.names = FALSE, na = "")
  cat("wrote", length(unique(d$batch)), "batches for", wv, "\n")
}
