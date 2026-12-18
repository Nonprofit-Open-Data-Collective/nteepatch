# 34_name_test.R: can a reviewer pick a code from the name alone? Test brief H (inst/prompts/H_name_only.md)
# on 120 conflict-pilot orgs whose code was judged from their mission (ntee_labels), with text removed.
#   Rscript 34_name_test.R          -> writes output/adjudication/name_test/progs_batch_001.csv
#   Rscript 34_name_test.R score    -> scores reviewed_progs_batch_001.csv against the labels
ROOT <- "D:/BMF_NTEE_AUDIT"; NT <- file.path(ROOT, "output/adjudication/name_test")
load(file.path(ROOT, "data/ntee_labels.rda"))
p <- ntee_labels[ntee_labels$label_set == "conflict pilot 2026-12", ]
set.seed(34); p <- p[sample(nrow(p), 120), ]
args <- commandArgs(trailingOnly = TRUE)
if (!length(args)) {
  defs <- read.csv(file.path(ROOT, "reference/lookups/ntee_code.csv"), colClasses = "character")
  dd <- setNames(defs$ntee_code_definition, defs$ntee_code)
  cl <- vapply(strsplit(p$candidates, ";"), function(v) { v <- sample(trimws(v))
    paste(sprintf("%s {%s}", v, ifelse(is.na(dd[v]), "major group, field unspecified", dd[v])), collapse = " ;; ") }, "")
  write.csv(data.frame(ein2 = p$ein2, org_name = p$org_name, subsection = p$subsection, mission = "", programs = "",
                       candidate_list = cl), file.path(NT, "progs_batch_001.csv"), row.names = FALSE)
  cat("wrote", nrow(p), "rows\n")
} else {
  r <- read.csv(file.path(NT, "reviewed_progs_batch_001.csv"), colClasses = "character")
  x <- merge(p, r, by = "ein2"); x$conf <- tolower(trimws(x$confidence))
  x$ans <- ifelse(x$conf == "none", "", ifelse(trimws(x$none_fit_alternative) != "", toupper(trimws(x$none_fit_alternative)), toupper(trimws(x$best))))
  ok <- function(code, acc) mapply(function(c, a) c != "" && c %in% trimws(strsplit(a, ";")[[1]]), code, acc)
  x$name_ok <- ok(x$ans, x$acceptable_codes); x$rule_ok <- x$rule_acceptable %in% c("TRUE", "True", "true", "1", TRUE)
  s <- do.call(rbind, lapply(split(x, x$conf), function(g) data.frame(confidence = g$conf[1], n = nrow(g),
        name_acceptable = round(100 * mean(g$name_ok)), hybrid_acceptable_same_orgs = round(100 * mean(g$rule_ok)))))
  print(s, row.names = FALSE)
  a <- x[x$conf != "none", ]
  cat(sprintf("answered %d of %d; name review acceptable %.0f%% vs hybrid rule %.0f%% on the same orgs\n",
              nrow(a), nrow(x), 100 * mean(a$name_ok), 100 * mean(a$rule_ok)))
  write.csv(s, file.path(NT, "name_test_scores.csv"), row.names = FALSE)
}
