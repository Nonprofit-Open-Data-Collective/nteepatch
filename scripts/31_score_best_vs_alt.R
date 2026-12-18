# 31_score_best_vs_alt.R
# When a reviewer filled both `best` (a candidate) and `none_fit_alternative`, which is the better answer?
# An arbiter (inst/prompts/E_arbiter.md, blind, random order) judged 60 W1 rows. Decides the merge rule in 27.
O <- "D:/BMF_NTEE_AUDIT/output/adjudication/best_vs_alt"
k <- read.csv(file.path(O, "arbiter_key.csv"), colClasses = "character")
a <- read.csv(file.path(O, "arbiter_reviewed.csv"), colClasses = "character")
stopifnot(identical(k$ein2, a$ein2))
v <- toupper(a$verdict)
k$winner <- ifelse(v == "X", k$x_is, ifelse(v == "Y", ifelse(k$x_is == "best", "alt", "best"), tolower(v)))
k$verdict <- a$verdict; k$better_code <- a$better_code; k$notes <- a$notes
print(table(k$winner)); print(table(k$winner, k$confidence))
write.csv(k, file.path(O, "arbiter_scored.csv"), row.names = FALSE)
