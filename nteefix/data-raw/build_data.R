# Build the package datasets in nteefix/data/ from the pipeline outputs in D:/BMF_NTEE_AUDIT.
#   Rscript nteefix/data-raw/build_data.R
# Rerun after 19_ntee_best.R; then bump DataVintage / BuildVersion in DESCRIPTION if they changed.
ROOT <- "D:/BMF_NTEE_AUDIT"; PKG <- file.path(ROOT, "nteefix")
rd <- function(f, ...) read.csv(file.path(ROOT, f), colClasses = "character", na.strings = "", ...)
save_data <- function(...) { nm <- as.character(substitute(list(...)))[-1]
  for (n in nm) save(list = n, file = file.path(PKG, "data", paste0(n, ".rda")), compress = "xz", envir = parent.frame()) }

# ---- lookups ----
ntee_codes <- rd("reference/lookups/ntee_code.csv")[, c("ntee_code", "ntee_code_definition", "ntee_code_description", "naics_code", "effective_date")]
names(ntee_codes) <- c("ntee_code", "definition", "description", "naics_code", "effective_date")
nteev2_subsectors <- rd("reference/lookups/nteev2_subsector.csv")
names(nteev2_subsectors) <- c("subsector", "definition")
l5 <- rd("reference/lookups/ntee_legacy_5char.csv")
ntee_legacy_5char <- data.frame(ntee_legacy = l5$NTEE, nteev2 = l5$NTEE2)

# ---- crosswalks ----
ntee_code_xwalk <- rd("reference/xwalk/ntee_code_xwalk.csv")
ntee_ein_xwalk <- rd("reference/xwalk/ntee_ein_xwalk.csv")
ntee_subsection_rule <- data.frame(
  subsection = c("05","05","05","06","06","06","07","07","07","08","08","08","08","09","09","09","10","10","10","12","13","14","19","19"),
  rank       = c(1,2,3, 1,2,3, 1,2,3, 1,2,3,4, 1,2,3, 1,2,3, 1, 1, 1, 1,2),
  code_prefix = c("J40","J00","K", "S41","S40","S00", "N50","B83","N", "Y41","Y40","Y42","Y00", "Y43","Y40","Y00",
                  "Y42","Y40","Y00", "W80", "Y50", "W61", "W30","W00"),
  stringsAsFactors = FALSE)
ntee_subsection_rule$confidence <- ifelse(ntee_subsection_rule$subsection == "07", "medium", "high")

# ---- how well each fix works ----
ntee_fix_rules <- read.csv(file.path(PKG, "data-raw/fix_rules.csv"), na.strings = "", stringsAsFactors = FALSE)
cnt <- rd("output/ntee_best/ntee_best_counts_detail.csv")
cnt$n_eins <- as.integer(cnt$n_eins); cnt$pct <- as.numeric(cnt$pct)
ntee_best_counts <- cnt

# ---- labeled review sets ("ground truth") ----
# (1) 2,000-org pilot of conflicting codes: blind LLM review; for 800 of them a second review with program
#     text, and an arbiter where the two disagreed. label_code = the adjudicated answer.
pil <- rd("output/adjudication/pilot2k/pilot_scored.csv")
pt <- rd("output/adjudication/programs_test/programs_test_scored.csv")
ar <- rd("output/adjudication/programs_test/arbiter_scored.csv")
rv <- rd("output/adjudication/reviewed_cat2.csv"); rv <- rv[grepl("cat2-pilot", rv$reviewer), ]
inp <- do.call(rbind, lapply(Sys.glob(file.path(ROOT, "output/adjudication/pilot2k/batch_0*.csv")), read.csv, colClasses = "character"))
lab <- data.frame(label_set = "conflict pilot 2026-12", ein2 = pil$ein2, org_name = pil$org_name,
  subsection = inp$subsection[match(pil$ein2, inp$ein2)], task = "pick the best code for an org with conflicting valid codes",
  candidates = pil$candidates, rule = "hybrid", rule_code = pil$hybrid, stringsAsFactors = FALSE)
lab$label_code <- rv$code[match(lab$ein2, rv$ein2)]
lab$label_type <- rv$org_type[match(lab$ein2, rv$ein2)]
lab$label_confidence <- rv$confidence[match(lab$ein2, rv$ein2)]
lab$label_input <- ifelse(lab$ein2 %in% pt$ein2, "mission + programs", "mission")
k <- match(lab$ein2, pt$ein2)
lab$acceptable_codes <- ifelse(is.na(k), pil$acceptable, pt$acceptable_B[k])
lab$adjudication <- ifelse(lab$ein2 %in% ar$ein2, "two reviews + arbiter", ifelse(is.na(k), "one review", "two reviews agreed"))
lab$labeler <- "Claude Sonnet subagent (blind to rule output)"
lab$notes <- rv$notes[match(lab$ein2, rv$ein2)]
acc <- strsplit(ifelse(is.na(lab$acceptable_codes), "", lab$acceptable_codes), ";")
lab$rule_acceptable <- ifelse(is.na(lab$label_code), NA, mapply(function(r, a, l) r %in% c(a, l), lab$rule_code, acc, lab$label_code))

# (2) spot-check of invalid-code fixes: is the rule's resolved code acceptable given the mission?
sc <- rd("output/mission_review/reviewed_spotcheck.csv")
lab2 <- data.frame(label_set = "invalid-code fix spot-check 2026-12", ein2 = sc$ein2, org_name = sc$bmf_name, subsection = NA,
  task = paste0("check the fix for raw code ", sc$code, " (", sc$kind, ")"), candidates = NA, rule = sc$res_method,
  rule_code = sc$resolved, label_code = ifelse(sc$agree == "yes", sc$resolved, sc$better_code), label_type = NA,
  label_confidence = NA, label_input = "mission", acceptable_codes = NA, adjudication = "one review",
  labeler = "Claude subagent (blind to rule output)", notes = sc$notes, rule_acceptable = sc$agree == "yes", stringsAsFactors = FALSE)
ntee_labels <- rbind(lab, lab2[, names(lab)])
ntee_labels <- ntee_labels[order(ntee_labels$label_set, ntee_labels$ein2), ]
rownames(ntee_labels) <- NULL

# ---- the product: one row per EIN (slim; ~13 MB). The full file with histories is a release asset. ----
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb())
bf <- Sys.glob(file.path(ROOT, "output/ntee_best/ntee_best_compact_v*.parquet")); bf <- bf[length(bf)]
ntee_best <- dbGetQuery(con, sprintf("
  SELECT CAST(replace(substr(ein2, 5), '-', '') AS INTEGER) AS ein, best_ntee, nteev2, org_type,
    confidence AS confidence, CAST(substr(category, 1, 1) AS INTEGER) AS category,
    regexp_replace(regexp_replace(method, ', wave W[0-9]', ''), ' \\(.*$', '') AS method, version
  FROM '%s' ORDER BY ein", bf))
dbDisconnect(con, shutdown = TRUE)
BUILD <- unique(ntee_best$version); stopifnot(length(BUILD) == 1); ntee_best$version <- NULL
for (v in c("best_ntee", "nteev2", "org_type", "method")) ntee_best[[v]] <- factor(ntee_best[[v]])
ntee_best$confidence <- factor(ntee_best$confidence, levels = c("high", "medium", "low", "none"))
attr(ntee_best, "build_version") <- BUILD

dir.create(file.path(PKG, "data"), showWarnings = FALSE)
save_data(ntee_codes, nteev2_subsectors, ntee_legacy_5char, ntee_code_xwalk, ntee_ein_xwalk,
          ntee_subsection_rule, ntee_fix_rules, ntee_best_counts, ntee_labels, ntee_best)
cat("build version", BUILD, "\n")
for (n in list.files(file.path(PKG, "data"))) cat(sprintf("%-28s %8.0f KB\n", n, file.size(file.path(PKG, "data", n)) / 1024))
cat("labels:", nrow(ntee_labels), "| hybrid acceptable in pilot:", round(100 * mean(lab$rule_acceptable, na.rm = TRUE), 1), "%\n")

# prompts travel with the package
file.copy(Sys.glob(file.path(ROOT, "prompts/*.md")), file.path(PKG, "inst/prompts"), overwrite = TRUE)
