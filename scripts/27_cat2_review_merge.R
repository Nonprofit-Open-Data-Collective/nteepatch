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
  x$ans <- ifelse(x$confidence == "none", "", ifelse(x$best != "", x$best, x$alt))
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
out$org_type[!out$org_type %in% c("RG","MS","MM","PA","AA","NS","MT","RP")] <- "RG"

lk <- read.csv(file.path(ROOT, "reference/lookups/ntee_code.csv"), colClasses = "character")$ntee_code
valid <- out$code %in% lk | grepl("^[A-Z]00$", out$code)
cat("answers", nrow(out), "| empty", sum(out$code == ""), "| invalid", sum(out$code != "" & !valid), "\n")
if (any(out$code != "" & !valid)) print(out[out$code != "" & !valid, c("ein2", "code", "source")])
out <- out[out$code != "" & valid & out$confidence %in% c("high", "medium", "low"), ]
out$reviewer <- "claude-subagent cat2-pilot 2026-12-17"
print(table(out$source, out$confidence))
write.csv(out, file.path(AD, "reviewed_cat2.csv"), row.names = FALSE, na = "")
