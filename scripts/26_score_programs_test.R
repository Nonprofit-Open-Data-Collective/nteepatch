# 26_score_programs_test.R: score the programs test (800 pilot orgs with Form 990 program text).
# Arms: A = pilot round (mission only), B = mission + programs, C = mission only, rerun.
# An org's answer is the reviewer's best, else the write-in alternative; rows rated "none" have no answer.
# Phase 1 (no arbiter file yet): agreement, confidence, rule scores per arm; writes arbiter input for the
#   B vs C disagreements, with the two answers shown as X / Y in random order.
# Phase 2 (arbiter_reviewed.csv exists): which arm the arbiter backs.
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; DIR <- file.path(ROOT, "output/adjudication/programs_test")
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"), read_only = TRUE)
p <- dbGetQuery(con, "SELECT k.ein2, k.stratum, k.subsection, k.candidates, k.hybrid, k.org_name, k.mission, t.programs, t.mission_src
                      FROM pilot2k k JOIN progtest t USING (ein2)")
dbDisconnect(con, shutdown = TRUE)
rd <- function(pat) {
  x <- do.call(rbind, lapply(Sys.glob(pat), read.csv, colClasses = "character", strip.white = TRUE))
  x <- x[!duplicated(x$ein2), ]
  x$best <- toupper(trimws(x$best)); x$alt <- toupper(trimws(x$none_fit_alternative))
  x$acceptable <- toupper(gsub("\\s", "", x$acceptable)); x$confidence <- tolower(trimws(x$confidence))
  x$ans <- ifelse(x$confidence == "none", "", ifelse(x$best != "", x$best, x$alt))
  x[, c("ein2", "best", "best_type", "acceptable", "alt", "ans", "confidence", "notes")] }
arms <- list(A = rd(file.path(ROOT, "output/adjudication/pilot2k/reviewed_batch_*.csv")),
             B = rd(file.path(DIR, "reviewed_progs_batch_*.csv")),
             C = rd(file.path(DIR, "reviewed_mission_batch_*.csv")))
for (a in names(arms)) {
  x <- arms[[a]]; names(x)[-1] <- paste0(names(x)[-1], "_", a); p <- merge(p, x, by = "ein2", all.x = TRUE) }
cat("rows", nrow(p), "| missing B", sum(is.na(p$ans_B)), "| missing C", sum(is.na(p$ans_C)), "\n")
out <- character()
say <- function(...) { s <- sprintf(...); cat(s, "\n"); out <<- c(out, s) }
p$short <- nchar(p$mission) < 100

# ---- 1. confidence and coverage
say("\n## Reviewer confidence by arm (800 orgs)\n")
say("| arm | high | medium | low | none | no candidate fits (judged) |"); say("|---|---|---|---|---|---|")
for (a in c("A", "C", "B")) {
  cf <- factor(p[[paste0("confidence_", a)]], c("high", "medium", "low", "none")); j <- cf != "none"
  say("| %s | %s | %.1f%% |", a, paste(table(cf), collapse = " | "), 100 * mean(p[[paste0("best_", a)]][j] == ""))
}

# ---- 2. agreement between arms
agree <- function(a, b, sub = TRUE) {
  x <- p[[paste0("ans_", a)]]; y <- p[[paste0("ans_", b)]]; j <- sub & x != "" & y != ""
  accx <- strsplit(p[[paste0("acceptable_", a)]], ";"); accy <- strsplit(p[[paste0("acceptable_", b)]], ";")
  compat <- mapply(function(u, v, au, av) u == v || (u %in% av && v %in% au), x, y, accx, accy)
  c(n = sum(j), exact = round(100 * mean(x[j] == y[j]), 1), same_major = round(100 * mean(substr(x[j], 1, 1) == substr(y[j], 1, 1)), 1),
    compatible = round(100 * mean(compat[j]), 1)) }
say("\n## Agreement between arms (rows both judged)\n")
say("| pair | subset | n | same code | same major | compatible |"); say("|---|---|---|---|---|---|")
for (pr in list(c("A", "C"), c("A", "B"), c("C", "B"))) for (s in c("all", "short mission (<100 chars)", "longer mission")) {
  sub <- switch(s, all = rep(TRUE, nrow(p)), "short mission (<100 chars)" = p$short, "longer mission" = !p$short)
  g <- agree(pr[1], pr[2], sub)
  say("| %s vs %s | %s | %s |", pr[1], pr[2], s, paste(g, collapse = " | ")) }

# ---- 3. rule scores against each arm's answers
sub_pref <- list("05" = c("J40","J00","K"), "06" = c("S41","S40","S00"), "07" = c("N50","B83","N"), "08" = c("Y41","Y40","Y42","Y00"),
                 "09" = c("Y43","Y40","Y00"), "10" = c("Y42","Y40","Y00"), "12" = c("W80"), "13" = c("Y50"), "14" = c("W61"),
                 "19" = c("W30","W00"))
cands <- strsplit(p$candidates, ";"); subsec <- sprintf("%02d", suppressWarnings(as.integer(p$subsection)))
p$sub_rule <- vapply(seq_len(nrow(p)), function(i) {
  pref <- sub_pref[[subsec[i]]]; if (is.null(pref)) return(p$hybrid[i])
  for (q in pref) { hit <- cands[[i]][startsWith(cands[[i]], q)]; if (length(hit)) return(hit[1]) }
  p$hybrid[i] }, "")
say("\n## Rule scores judged by each arm (%% of judged rows where the rule's code is acceptable)\n")
say("| arm | n | hybrid | subsection rule | ceiling |"); say("|---|---|---|---|---|")
for (a in c("A", "C", "B")) {
  acc <- strsplit(p[[paste0("acceptable_", a)]], ";"); j <- p[[paste0("confidence_", a)]] != "none"
  okr <- function(r) round(100 * mean(mapply(function(c, x) c %in% x, p[[r]], acc)[j]), 1)
  say("| %s | %d | %.1f | %.1f | %.1f |", a, sum(j), okr("hybrid"), okr("sub_rule"),
      100 * mean((p[[paste0("acceptable_", a)]] != "")[j])) }

# ---- 4. arbiter input: B vs C disagreements (different answers, not mutually acceptable)
accB <- strsplit(p$acceptable_B, ";"); accC <- strsplit(p$acceptable_C, ";")
p$compat_BC <- mapply(function(u, v, au, av) u == v || (u != "" && v != "" && u %in% av && v %in% au), p$ans_B, p$ans_C, accB, accC)
dis <- p[!p$compat_BC, ]
set.seed(26); flip <- runif(nrow(dis)) < 0.5
defs <- read.csv(file.path(ROOT, "reference/lookups/ntee_code.csv"), colClasses = "character")
dd <- setNames(defs$ntee_code_definition, defs$ntee_code)
lab <- function(code, conf) ifelse(code == "", "(no code: reviewer judged the text uninformative)",
                                   sprintf("%s {%s}", code, ifelse(is.na(dd[code]), "major group, field unspecified", dd[code])))
dis$X <- ifelse(flip, lab(dis$ans_B), lab(dis$ans_C)); dis$Y <- ifelse(flip, lab(dis$ans_C), lab(dis$ans_B))
dis$x_is <- ifelse(flip, "B", "C")
dis <- dis[order(dis$ein2), ]
write.csv(dis[, c("ein2", "org_name", "subsection", "mission", "programs", "X", "Y")], file.path(DIR, "arbiter_input.csv"), row.names = FALSE, na = "")
write.csv(dis[, c("ein2", "x_is", "ans_B", "ans_C", "confidence_B", "confidence_C", "ans_A")], file.path(DIR, "arbiter_key.csv"), row.names = FALSE, na = "")
say("\nB vs C disagreements sent to the arbiter: %d of %d (%.1f%%)", nrow(dis), nrow(p), 100 * nrow(dis) / nrow(p))

# ---- 5. phase 2: arbiter verdicts
af <- file.path(DIR, "arbiter_reviewed.csv")
if (file.exists(af)) {
  v <- read.csv(af, colClasses = "character", strip.white = TRUE); v$verdict <- toupper(trimws(v$verdict))
  k <- merge(read.csv(file.path(DIR, "arbiter_key.csv"), colClasses = "character"), v, by = "ein2")
  k$winner <- with(k, ifelse(verdict == "BOTH", "both", ifelse(verdict == "NEITHER", "neither",
                     ifelse(verdict == "X", x_is, ifelse(verdict == "Y", ifelse(x_is == "B", "C", "B"), "?")))))
  k$short <- k$ein2 %in% p$ein2[p$short]
  say("\n## Arbiter verdicts on B vs C disagreements\n")
  say("| subset | n | programs arm (B) better | mission-only arm (C) better | both fine | neither |"); say("|---|---|---|---|---|---|")
  for (s in c("all", "short", "longer")) {
    kk <- switch(s, all = k, short = k[k$short, ], longer = k[!k$short, ])
    t <- table(factor(kk$winner, c("B", "C", "both", "neither")))
    say("| %s | %d | %s |", s, nrow(kk), paste(sprintf("%d (%.0f%%)", t, 100 * t / nrow(kk)), collapse = " | ")) }
  # net accuracy: rows where arms agree count as equal; arbiter decides the rest
  nB <- sum(k$winner %in% c("B", "both")); nC <- sum(k$winner %in% c("C", "both"))
  agreeN <- sum(p$compat_BC & p$ans_B != "")
  say("\nEstimated share right (agreement rows counted right for both; arbiter decides the rest): B %.1f%%, C %.1f%%",
      100 * (agreeN + nB) / nrow(p), 100 * (agreeN + nC) / nrow(p))
  write.csv(k, file.path(DIR, "arbiter_scored.csv"), row.names = FALSE, na = "")
}
write.csv(p[, c("ein2", "org_name", "stratum", "subsection", "candidates", "hybrid", "sub_rule", grep("_(A|B|C)$", names(p), value = TRUE), "compat_BC")],
          file.path(DIR, "programs_test_scored.csv"), row.names = FALSE, na = "")
writeLines(out, file.path(DIR, "scores.md"))
