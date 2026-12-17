# 17_score_rules_workflow.R
# (1) Score conflict-resolution rules against the blind mission review of 300 conflicted orgs.
# (2) Workflow table: every EIN in the panel, by situation and proposed resolution.
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output/adjudication")
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
on.exit(dbDisconnect(con, shutdown = TRUE))
q <- function(s) dbGetQuery(con, s)

# ---- 1. rule accuracy --------------------------------------------------------------------
rv <- read.csv(file.path(OUT, "sample_reviewed.csv"), colClasses = "character")
s <- merge(q("SELECT * FROM adj_sample"), rv[, c("ein2", "best", "acceptable", "confidence", "notes")], by = "ein2")
acc <- function(v, a) mapply(function(x, y) x %in% strsplit(y, ";\\s*")[[1]], v, a)
rules <- c("r_mode", "r_recent", "r_stable_recent", "r_mode_last10", "r_longest_run")
s$agree_all <- s$n_rule_answers == 1
s$dominant <- s$mode_share >= 0.8
for (r in rules) { s[[paste0(r, "_best")]] <- s[[r]] == s$best; s[[paste0(r, "_ok")]] <- acc(s[[r]], s$acceptable) }
s$any_ok <- s$best != "NONE"
score <- function(d, lab) {
  out <- data.frame(stratum = lab, n = nrow(d), pct_any_candidate_fits = round(100 * mean(d$any_ok)))
  for (r in rules) out[[paste0(sub("r_", "", r), "_ok")]] <- round(100 * mean(d[[paste0(r, "_ok")]]))
  for (r in rules) out[[paste0(sub("r_", "", r), "_best")]] <- round(100 * mean(d[[paste0(r, "_best")]]))
  out
}
tab <- rbind(score(s, "all (unweighted sample)"),
             score(s[s$conflict_class == "conflict: same major", ], "same major"),
             score(s[s$conflict_class == "conflict: different majors", ], "different majors"),
             score(s[s$mode_eq_recent, ], "mode = recent"),
             score(s[!s$mode_eq_recent, ], "mode != recent"),
             score(s[s$agree_all, ], "all rules agree"),
             score(s[!s$agree_all & s$dominant, ], "rules split, mode share >= 0.8"),
             score(s[!s$agree_all & !s$dominant, ], "rules split, mode share < 0.8"))
print(tab, row.names = FALSE)
write.csv(tab, file.path(OUT, "rule_scores.csv"), row.names = FALSE)
write.csv(s, file.path(OUT, "sample_scored.csv"), row.names = FALSE, na = "")

# ---- hybrid rule: mode if it holds >= 80% of years, else latest code held >= 3 years (else mode)
s$r_hybrid <- ifelse(s$mode_share >= 0.8, s$r_mode, s$r_stable_recent)
s$hyb_ok <- acc(s$r_hybrid, s$acceptable); s$hyb_best <- s$r_hybrid == s$best
s$cell <- paste(ifelse(s$conflict_class == "conflict: same major", "same", "diff"),
                ifelse(s$agree_all, "agree", ifelse(s$dominant, "split-dominant", "split")), sep = " / ")
h <- aggregate(cbind(n = 1, ok = hyb_ok, best = hyb_best, any_fit = any_ok) ~ cell, s, sum)
h$pct_ok <- round(100 * h$ok / h$n); h$pct_best <- round(100 * h$best / h$n); h$pct_any_fit <- round(100 * h$any_fit / h$n)
cat("\n== hybrid rule by cell (sample)\n"); print(h, row.names = FALSE)
cat("hybrid overall: ok", round(100 * mean(s$hyb_ok)), "% best", round(100 * mean(s$hyb_best)), "%\n")
write.csv(h, file.path(OUT, "hybrid_by_cell.csv"), row.names = FALSE)

# ---- 2. workflow table: every EIN in the raw panel -------------------------------------------
dbWriteTable(con, "tmp_cell_acc", h[, c("cell", "pct_ok", "n")], overwrite = TRUE)
w <- q("
WITH e AS (
  SELECT ein2, bool_or(code IS NOT NULL) any_code,
         count(DISTINCT code) FILTER (WHERE kind IN ('valid3','valid3mod','five')) n_valid
  FROM rc_obs GROUP BY ein2),
a AS (SELECT *, CASE WHEN conflict_class = 'conflict: same major' THEN 'same' ELSE 'diff' END || ' / ' ||
                CASE WHEN n_rule_answers = 1 THEN 'agree' WHEN mode_share >= 0.8 THEN 'split-dominant' ELSE 'split' END cell
      FROM adj_ein),
j AS (
  SELECT e.ein2, a.conflict_class, a.cell, b.best_basis, b.best_confidence, m.ein2 IS NOT NULL has_mission,
    CASE WHEN NOT e.any_code THEN '1 never coded'
         WHEN a.ein2 IS NULL THEN '2 only invalid/ambiguous codes'
         WHEN a.conflict_class = 'single' THEN '3 single valid code'
         WHEN a.conflict_class = 'conflict: same major' THEN '4 conflict, same major'
         ELSE '5 conflict, different majors' END situation
  FROM e LEFT JOIN a USING (ein2) LEFT JOIN ein_bundle b USING (ein2) LEFT JOIN efile_mission m USING (ein2))
SELECT situation,
  CASE
    WHEN situation LIKE '1%' THEN CASE WHEN has_mission THEN 'needs coding: mission available' ELSE 'unresolvable: no code, no mission' END
    WHEN situation LIKE '2%' THEN CASE
         WHEN best_confidence = 'high' THEN 'auto: ' || best_basis || ' (high)'
         WHEN best_confidence = 'medium' THEN 'auto: ' || best_basis || ' (medium)'
         WHEN best_confidence = 'low' AND has_mission THEN 'adjudicate: low confidence, mission available'
         WHEN best_confidence = 'low' THEN 'auto, low: ' || best_basis || ' (no mission)'
         WHEN has_mission THEN 'adjudicate: no evidence, mission available'
         ELSE 'unresolved: fallback code, no mission' END
    WHEN situation LIKE '3%' THEN 'auto: single code (high)'
    WHEN cell IN ('same / agree','same / split-dominant','same / split') THEN 'auto: hybrid rule, hierarchical conflict (high)'
    WHEN cell IN ('diff / agree','diff / split-dominant') THEN 'auto: hybrid rule (medium)'
    WHEN has_mission THEN 'adjudicate: split rules across majors, mission available'
    ELSE 'auto, low: hybrid rule, no mission' END resolution,
  count(*) n_eins
FROM j GROUP BY 1, 2 ORDER BY 1, 3 DESC")
w$pct <- round(100 * w$n_eins / sum(w$n_eins), 2)
cat("\n== workflow table\n"); print(w, row.names = FALSE)
write.csv(w, file.path(OUT, "workflow_counts.csv"), row.names = FALSE)
w$lane <- ifelse(grepl("^auto: ", w$resolution), "automatic", ifelse(grepl("^auto, low", w$resolution), "automatic, low confidence",
          ifelse(grepl("^adjudicate|^needs coding", w$resolution), "adjudication (mission available)", "unresolvable")))
l <- aggregate(n_eins ~ lane, w, sum); l$pct <- round(100 * l$n_eins / sum(l$n_eins), 2)
cat("\n== lanes\n"); print(l[order(-l$n_eins), ], row.names = FALSE)
write.csv(l, file.path(OUT, "workflow_lanes.csv"), row.names = FALSE)
