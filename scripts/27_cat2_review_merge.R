# 27_cat2_review_merge.R: one reviewed answer per EIN for the category 2 reviews so far.
#   - programs test orgs (800): mission + programs answer (arm B); where B and the mission-only rerun
#     (arm C) disagreed, the arbiter's verdict decides (B / BOTH -> B, C -> C, NEITHER -> arbiter's code).
#   - other pilot2k orgs (1,200): the pilot answer (mission only).
# Answer = reviewer's best candidate, else the write-in alternative. Rows judged "none" (uninformative)
# or without an answer are skipped, so those orgs keep their rule-based code.
# Codes must be in the NTEE lookup or a major-group x00 code. Writes output/adjudication/reviewed_cat2.csv.
ROOT <- "D:/BMF_NTEE_AUDIT"; AD <- file.path(ROOT, "output/adjudication")
rd <- function(pat) {
  x <- do.call(rbind, lapply(Sys.glob(pat), read.csv, colClasses = "character", strip.white = TRUE))
  x <- x[!duplicated(x$ein2), ]
  x$best <- toupper(trimws(x$best)); x$alt <- toupper(trimws(x$none_fit_alternative)); x$confidence <- tolower(trimws(x$confidence))
  # when both are filled the alternative wins: arbiter on 60 W1 rows found alt better 49, both fine 11, best better 0 (31_score_best_vs_alt.R)
  x$ans <- ifelse(x$confidence == "none", "", ifelse(x$alt != "", x$alt, x$best))
  x$best_type <- toupper(trimws(x$best_type)); x }
A <- rd(file.path(AD, "pilot2k/reviewed_batch_*.csv"))
B <- rd(file.path(AD, "programs_test/reviewed_progs_batch_*.csv"))
C <- rd(file.path(AD, "programs_test/reviewed_mission_batch_*.csv"))
k <- read.csv(file.path(AD, "programs_test/arbiter_key.csv"), colClasses = "character")
v <- read.csv(file.path(AD, "programs_test/arbiter_reviewed.csv"), colClasses = "character", strip.white = TRUE)
k <- merge(k, v, by = "ein2"); k$verdict <- toupper(k$verdict)
k$winner <- with(k, ifelse(verdict %in% c("BOTH"), "B", ifelse(verdict == "NEITHER", "N",
                 ifelse(verdict == "X", x_is, ifelse(x_is == "B", "C", "B")))))

out <- data.frame(ein2 = B$ein2, code = B$ans, org_type = B$best_type, confidence = B$confidence,
                  source = "mission + programs review", notes = B$notes)
for (i in which(out$ein2 %in% k$ein2)) {
  w <- k[k$ein2 == out$ein2[i], ]
  if (w$winner == "C") { r <- C[C$ein2 == out$ein2[i], ]
    out[i, c("code", "org_type", "confidence")] <- c(r$ans, r$best_type, r$confidence)
    out$source[i] <- "mission review; arbiter preferred over mission + programs" }
  if (w$winner == "N") { out$code[i] <- toupper(trimws(w$better_code)); out$confidence[i] <- "medium"
    out$source[i] <- "arbiter code (neither review fit)" }
  if (w$winner == "B") out$source[i] <- "mission + programs review; arbiter preferred"
  out$notes[i] <- paste(out$notes[i], "| arbiter:", w$notes)
}
a <- A[!A$ein2 %in% out$ein2, ]
out <- rbind(out, data.frame(ein2 = a$ein2, code = a$ans, org_type = a$best_type, confidence = a$confidence,
                             source = "mission review", notes = a$notes))
out$reviewer <- "claude-subagent cat2-pilot 2026-12-17"

# ---- review waves (scripts/29_review_plan.R): output/review_plan/W*/reviewed_progs_batch_NNN.csv
for (wd in Sys.glob(file.path(ROOT, "output/review_plan/W*"))) {
  rf <- Sys.glob(file.path(wd, "reviewed_progs_batch_*.csv")); if (!length(rf)) next
  w <- rd(file.path(wd, "reviewed_progs_batch_*.csv"))
  inp <- do.call(rbind, lapply(Sys.glob(file.path(wd, "progs_batch_*.csv")), read.csv, colClasses = "character"))
  w <- merge(w, inp[, c("ein2", "org_name", "subsection")], by = "ein2")
  # known fixes from earlier reviews
  fx1 <- grepl("CREDIT UNION", toupper(w$org_name)) & w$ans != "W61" & substr(w$ans, 1, 1) %in% c("Q", "W")
  w$ans[fx1] <- "W61"
  fx2 <- sprintf("%02d", suppressWarnings(as.integer(w$subsection))) == "08" & w$ans == "Y42"
  w$ans[fx2] <- "Y41"
  cat(basename(wd), ": answers", nrow(w), "| credit union fixes", sum(fx1), "| 501(c)(8) Y42->Y41", sum(fx2), "\n")
  # a later wave (W5 Schedule O, W6 name only; scripts/33) replaces an earlier answer only where that was empty
  lk0 <- read.csv(file.path(ROOT, "reference/lookups/ntee_code.csv"), colClasses = "character")$ntee_code
  empty_before <- out$ein2[out$code == "" | out$confidence == "none" | !(out$code %in% lk0 | grepl("^[A-Z]00$", out$code))]
  w <- w[!w$ein2 %in% out$ein2 | (w$ein2 %in% empty_before & w$ans != "" & w$confidence != "none"), ]
  out <- out[!out$ein2 %in% w$ein2, ]
  what <- switch(basename(wd), W5 = "mission + programs + Schedule O review", W6 = "name review", "mission + programs review")
  out <- rbind(out, data.frame(ein2 = w$ein2, code = w$ans, org_type = w$best_type, confidence = w$confidence,
    source = paste0(what, ", wave ", basename(wd)), notes = w$notes,
    reviewer = sprintf("claude-subagent %s 2026-12-17", basename(wd))))
}
out$org_type[!out$org_type %in% c("RG","MS","MM","PA","AA","NS","MT","RP")] <- "RG"

lk <- read.csv(file.path(ROOT, "reference/lookups/ntee_code.csv"), colClasses = "character")$ntee_code
valid <- out$code %in% lk | grepl("^[A-Z]00$", out$code)
cat("answers", nrow(out), "| empty", sum(out$code == ""), "| invalid", sum(out$code != "" & !valid), "\n")
if (any(out$code != "" & !valid)) print(out[out$code != "" & !valid, c("ein2", "code", "source")])
out <- out[out$code != "" & valid & out$confidence %in% c("high", "medium", "low"), ]
print(table(out$source, out$confidence))
write.csv(out, file.path(AD, "reviewed_cat2.csv"), row.names = FALSE, na = "")
