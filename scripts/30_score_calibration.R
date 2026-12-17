# 30_score_calibration.R: can a cheaper model (Haiku) replace Sonnet for the remaining reviews?
# Same 800 orgs, inputs and brief as the Sonnet mission + programs arm (B) of the programs test.
# Arms: H = Haiku (mission + programs), B = Sonnet (mission + programs), C = Sonnet (mission only, rerun).
# Phase 1: agreement, confidence, rule scores; arbiter input for H vs B disagreements (answers shown as X / Y
#   in random order). Phase 2 (arbiter_reviewed.csv exists): who the arbiter backs; net accuracy difference.
ROOT <- "D:/BMF_NTEE_AUDIT"; DIR <- file.path(ROOT, "output/adjudication/calibration"); PT <- file.path(ROOT, "output/adjudication/programs_test")
rd <- function(pat) {
  x <- do.call(rbind, lapply(Sys.glob(pat), read.csv, colClasses = "character", strip.white = TRUE))
  x <- x[!duplicated(x$ein2), ]
  x$best <- toupper(trimws(x$best)); x$alt <- toupper(trimws(x$none_fit_alternative))
  x$acceptable <- toupper(gsub("\\s", "", x$acceptable)); x$confidence <- tolower(trimws(x$confidence))
  x$ans <- ifelse(x$confidence == "none", "", ifelse(x$best != "", x$best, x$alt))
  x[, c("ein2", "best", "best_type", "acceptable", "ans", "confidence", "notes")] }
arms <- list(H = rd(file.path(DIR, "reviewed_haiku_batch_*.csv")), B = rd(file.path(PT, "reviewed_progs_batch_*.csv")),
             C = rd(file.path(PT, "reviewed_mission_batch_*.csv")))
sc <- read.csv(file.path(PT, "programs_test_scored.csv"), colClasses = "character")
p <- sc[, c("ein2", "org_name", "subsection", "candidates", "hybrid", "sub_rule")]
for (a in names(arms)) { x <- arms[[a]]; names(x)[-1] <- paste0(names(x)[-1], "_", a); p <- merge(p, x, by = "ein2", all.x = TRUE) }
inp <- do.call(rbind, lapply(Sys.glob(file.path(DIR, "progs_batch_*.csv")), read.csv, colClasses = "character"))
p <- merge(p, inp[, c("ein2", "mission", "programs")], by = "ein2")
cat("rows", nrow(p), "| missing H", sum(is.na(p$ans_H)), "\n")
p <- p[!is.na(p$ans_H), ]
out <- character(); say <- function(...) { s <- sprintf(...); cat(s, "\n"); out <<- c(out, s) }

# lookup validity of Haiku codes
lk <- read.csv(file.path(ROOT, "reference/lookups/ntee_code.csv"), colClasses = "character")$ntee_code
bad <- p$ans_H != "" & !(p$ans_H %in% lk | grepl("^[A-Z]00$", p$ans_H))
say("Haiku answers not in the NTEE lookup: %d", sum(bad))

say("\n## Reviewer confidence (%d orgs)\n", nrow(p))
say("| arm | high | medium | low | none | no candidate fits (judged) |"); say("|---|---|---|---|---|---|")
for (a in c("H", "B", "C")) {
  cf <- factor(p[[paste0("confidence_", a)]], c("high", "medium", "low", "none")); j <- cf != "none"
  say("| %s | %s | %.1f%% |", a, paste(table(cf), collapse = " | "), 100 * mean(p[[paste0("best_", a)]][j] == "")) }

compat <- function(a, b) {
  x <- p[[paste0("ans_", a)]]; y <- p[[paste0("ans_", b)]]
  ax <- strsplit(p[[paste0("acceptable_", a)]], ";"); ay <- strsplit(p[[paste0("acceptable_", b)]], ";")
  mapply(function(u, v, au, av) u == v || (u != "" && v != "" && u %in% av && v %in% au), x, y, ax, ay) }
agree <- function(a, b) {
  x <- p[[paste0("ans_", a)]]; y <- p[[paste0("ans_", b)]]; j <- x != "" & y != ""
  c(n = sum(j), same = round(100 * mean(x[j] == y[j]), 1), major = round(100 * mean(substr(x[j], 1, 1) == substr(y[j], 1, 1)), 1),
    compatible = round(100 * mean(compat(a, b)[j]), 1)) }
say("\n## Agreement (rows both judged)\n")
say("| pair | n | same code | same major | compatible |"); say("|---|---|---|---|---|")
for (pr in list(c("H", "B"), c("H", "C"), c("C", "B"))) say("| %s vs %s | %s |", pr[1], pr[2], paste(agree(pr[1], pr[2]), collapse = " | "))
say("\n(C vs B differs in model run *and* information, so it is an upper bound on Sonnet run-to-run noise with programs.)")

say("\n## Rule scores judged by each arm (%% acceptable)\n")
say("| arm | hybrid | subsection rule | ceiling |"); say("|---|---|---|---|")
for (a in c("H", "B", "C")) {
  acc <- strsplit(p[[paste0("acceptable_", a)]], ";"); j <- p[[paste0("confidence_", a)]] != "none"
  okr <- function(r) round(100 * mean(mapply(function(c, x) c %in% x, p[[r]], acc)[j]), 1)
  say("| %s | %.1f | %.1f | %.1f |", a, okr("hybrid"), okr("sub_rule"), 100 * mean((p[[paste0("acceptable_", a)]] != "")[j])) }

# arbiter input: H vs B disagreements
p$compat_HB <- compat("H", "B")
dis <- p[!p$compat_HB, ]
defs <- read.csv(file.path(ROOT, "reference/lookups/ntee_code.csv"), colClasses = "character")
dd <- setNames(defs$ntee_code_definition, defs$ntee_code)
lab <- function(code) ifelse(code == "", "(no code: reviewer judged the text uninformative)",
                             sprintf("%s {%s}", code, ifelse(is.na(dd[code]), "major group, field unspecified", dd[code])))
set.seed(30); flip <- runif(nrow(dis)) < 0.5
dis$X <- ifelse(flip, lab(dis$ans_H), lab(dis$ans_B)); dis$Y <- ifelse(flip, lab(dis$ans_B), lab(dis$ans_H))
dis$x_is <- ifelse(flip, "H", "B"); dis <- dis[order(dis$ein2), ]
write.csv(dis[, c("ein2", "org_name", "subsection", "mission", "programs", "X", "Y")], file.path(DIR, "arbiter_input.csv"), row.names = FALSE, na = "")
write.csv(dis[, c("ein2", "x_is", "ans_H", "ans_B", "confidence_H", "confidence_B")], file.path(DIR, "arbiter_key.csv"), row.names = FALSE, na = "")
say("\nH vs B disagreements sent to the arbiter: %d of %d (%.1f%%)", nrow(dis), nrow(p), 100 * nrow(dis) / nrow(p))

af <- file.path(DIR, "arbiter_reviewed.csv")
if (file.exists(af)) {
  v <- read.csv(af, colClasses = "character", strip.white = TRUE); v$verdict <- toupper(trimws(v$verdict))
  k <- merge(read.csv(file.path(DIR, "arbiter_key.csv"), colClasses = "character"), v, by = "ein2")
  k$winner <- with(k, ifelse(verdict == "BOTH", "both", ifelse(verdict == "NEITHER", "neither",
                     ifelse(verdict == "X", x_is, ifelse(x_is == "H", "B", "H")))))
  t <- table(factor(k$winner, c("H", "B", "both", "neither")))
  say("\n## Arbiter verdicts on H vs B disagreements (n = %d)\n", nrow(k))
  say("| Haiku better | Sonnet better | both fine | neither |"); say("|---|---|---|---|")
  say("| %s |", paste(sprintf("%d (%.0f%%)", t, 100 * t / nrow(k)), collapse = " | "))
  say("\nNet: Sonnet right on %d more orgs than Haiku out of %d (%.1f percentage points).", t[["B"]] - t[["H"]], nrow(p),
      100 * (t[["B"]] - t[["H"]]) / nrow(p))
  write.csv(k, file.path(DIR, "arbiter_scored.csv"), row.names = FALSE, na = "")
}
write.csv(p[, setdiff(names(p), c("mission", "programs"))], file.path(DIR, "calibration_scored.csv"), row.names = FALSE, na = "")
writeLines(out, file.path(DIR, "scores.md"))
