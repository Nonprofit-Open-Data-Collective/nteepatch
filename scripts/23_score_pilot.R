# 23_score_pilot.R: score rules on the 2,000-org category 2 pilot (cross-major conflicts).
# ok = rule's code is among the reviewer's acceptable codes; exact = equals the reviewer's best.
# Rows where the mission was uninformative (confidence none) are excluded from rates.
# Also tests a learned "major-pair" rule: for each unordered pair of major groups, choose the group
# reviewers prefer (2-fold cross-validated, falls back to hybrid when the pair is unseen or tied).
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; DIR <- file.path(ROOT, "output/adjudication/pilot2k")
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"), read_only = TRUE)
p <- dbGetQuery(con, "SELECT * FROM pilot2k"); dbDisconnect(con, shutdown = TRUE)
rv <- do.call(rbind, lapply(Sys.glob(file.path(DIR, "reviewed_batch_*.csv")), read.csv, colClasses = "character", strip.white = TRUE))
rv <- rv[!duplicated(rv$ein2), ]
cat("pilot", nrow(p), "| reviewed", nrow(rv), "| missing", sum(!p$ein2 %in% rv$ein2), "\n")
d <- merge(p, rv, by = "ein2")
d$best <- toupper(trimws(d$best)); d$acceptable <- toupper(gsub("\\s", "", d$acceptable)); d$confidence <- tolower(d$confidence)
names(d)[names(d) == "confidence"] <- "rev_conf"
acc <- strsplit(d$acceptable, ";")
judged <- d$rev_conf != "none"
cat("\nreviewer confidence\n"); print(table(d$rev_conf))
cat("no candidate fits (judged rows):", sum(judged & d$best == ""), "of", sum(judged),
    sprintf("(%.1f%%)", 100 * mean(d$best[judged] == "")), "\n")

rules <- c(hybrid = "hybrid", mode = "r_mode", recent = "r_recent", stable_recent = "r_stable_recent",
           mode_last10 = "r_mode_last10", longest_run = "r_longest_run")

# learned major-pair rule, 2-fold CV
maj <- function(x) substr(x, 1, 1)
cands <- strsplit(d$candidates, ";")
pairkey <- vapply(cands, function(v) paste(sort(unique(maj(v))), collapse = ""), "")
fold <- (seq_len(nrow(d)) %% 2) + 1
d$pair_rule <- d$hybrid
for (f in 1:2) {
  tr <- fold != f & judged & d$best != ""
  tab <- table(pairkey[tr], maj(d$best[tr]))
  for (i in which(fold == f)) {
    k <- pairkey[i]; if (!k %in% rownames(tab)) next
    cnt <- tab[k, ]; cnt <- cnt[names(cnt) %in% maj(cands[[i]])]
    if (length(cnt) == 0 || sum(cnt) < 5 || sum(cnt == max(cnt)) > 1) next
    win <- names(which.max(cnt))
    if (maj(d$hybrid[i]) == win) next
    # within the winning major, take the rule pick if it is there, else the first candidate in that major
    pick <- intersect(c(d$r_mode[i], d$r_recent[i], d$r_stable_recent[i]), cands[[i]][maj(cands[[i]]) == win])
    d$pair_rule[i] <- if (length(pick)) pick[1] else cands[[i]][maj(cands[[i]]) == win][1]
  }
}
rules <- c(rules, pair_rule_cv = "pair_rule")

score <- function(sub) {
  a <- acc[sub]
  do.call(rbind, lapply(names(rules), function(r) {
    code <- d[[rules[[r]]]][sub]
    ok <- mapply(function(c, x) !is.na(c) && c %in% x, code, a)
    # looser: rule's major group matches the reviewer's answer (best, else the write-in alternative)
    ans <- ifelse(d$best[sub] != "", d$best[sub], toupper(trimws(d$none_fit_alternative[sub])))
    same_major <- substr(code, 1, 1) == substr(ans, 1, 1) & ans != ""
    data.frame(rule = r, n = sum(sub), pct_ok = round(100 * mean(ok), 1), pct_exact = round(100 * mean(code == d$best[sub]), 1),
               pct_same_major = round(100 * mean(same_major), 1))
  }))
}
res <- rbind(cbind(stratum = "all", score(judged)),
             cbind(stratum = "medium", score(judged & d$stratum == "medium")),
             cbind(stratum = "low", score(judged & d$stratum == "low")),
             cbind(stratum = "reviewer high conf", score(judged & d$rev_conf == "high")))
print(res, row.names = FALSE)
write.csv(res, file.path(DIR, "rule_scores.csv"), row.names = FALSE)

# where the hybrid rule fails: which major pairs, and what reviewers chose instead
d$hyb_ok <- mapply(function(c, x) c %in% x, d$hybrid, acc)
fail <- d[judged & !d$hyb_ok, ]
ft <- as.data.frame(table(pair = pairkey[judged & !d$hyb_ok], hybrid_major = maj(fail$hybrid), chosen_major = ifelse(fail$best == "", "none fit", maj(fail$best))))
ft <- ft[ft$Freq > 0, ]; ft <- ft[order(-ft$Freq), ]
cat("\nhybrid failures by major pair (top 15)\n"); print(head(ft, 15), row.names = FALSE)
write.csv(ft, file.path(DIR, "hybrid_failures_by_pair.csv"), row.names = FALSE)
pt <- as.data.frame(table(pair = pairkey[judged]))
pt$hyb_ok <- tapply(d$hyb_ok[judged], pairkey[judged], mean)[as.character(pt$pair)]
pt <- pt[order(-pt$Freq), ]; cat("\nhybrid ok rate by major pair (top 15)\n"); pt$hyb_ok <- round(100 * pt$hyb_ok, 1); print(head(pt, 15), row.names = FALSE)
write.csv(d[, c("ein2","org_name","stratum","candidates","hybrid","r_mode","r_recent","pair_rule","best","best_type","acceptable",
                "none_fit_alternative","rev_conf","notes")], file.path(DIR, "pilot_scored.csv"), row.names = FALSE, na = "")

# ---- subsection rule: when a candidate matches the code implied by the 501(c) subsection, take it
# (05 J40 labor / K agriculture; 06 S41; 07 N50/B83; 08 Y41; 09 Y43; 10 Y42; 12 W80; 13 Y50; 14 W61;
#  19 W30); otherwise hybrid. Then the same with the learned pair rule as the fallback.
sub_pref <- list("05" = c("J40","J00","K"), "06" = c("S41","S40","S00"), "07" = c("N50","B83","N"), "08" = c("Y41","Y40","Y42","Y00"),
                 "09" = c("Y43","Y40","Y00"), "10" = c("Y42","Y40","Y00"), "12" = c("W80"), "13" = c("Y50"), "14" = c("W61"),
                 "19" = c("W30","W00"))
subsec <- sprintf("%02d", suppressWarnings(as.integer(d$subsection)))
sub_pick <- function(i, fallback) {
  pref <- sub_pref[[subsec[i]]]; if (is.null(pref)) return(fallback)
  for (p in pref) { hit <- cands[[i]][startsWith(cands[[i]], p)]; if (length(hit)) return(hit[1]) }
  fallback }
d$sub_rule <- vapply(seq_len(nrow(d)), function(i) sub_pick(i, d$hybrid[i]), "")
d$sub_pair_rule <- vapply(seq_len(nrow(d)), function(i) sub_pick(i, d$pair_rule[i]), "")
rules <- c(hybrid = "hybrid", pair_rule_cv = "pair_rule", subsection = "sub_rule", subsection_then_pair = "sub_pair_rule")
res2 <- rbind(cbind(stratum = "all", score(judged)), cbind(stratum = "non-501(c)(3)", score(judged & subsec != "03")),
              cbind(stratum = "501(c)(3)", score(judged & subsec == "03")))
cat("\n== subsection rule\n"); print(res2, row.names = FALSE)
cat("\nchanged by subsection rule:", sum(d$sub_rule != d$hybrid), "| subsection mix:\n"); print(table(subsec))
write.csv(res2, file.path(DIR, "rule_scores_subsection.csv"), row.names = FALSE)
# ceiling: reviewer found an acceptable candidate
cat("\nceiling (some candidate acceptable):", round(100 * mean(lengths(acc[judged]) > 0 & d$acceptable[judged] != ""), 1), "%\n")
