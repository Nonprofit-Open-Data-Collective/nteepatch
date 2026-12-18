b <- read.csv("output/reviewer_bundle/reviewer_bundle_v1-2026-12-16.csv")
n <- names(b); print(n[grep("label|review_dec|best_guess|ruling", n)])
x <- b[b$review_queue == "reviewed", ][1:3, ]
for (c in c("raw_codes_label", "best_guess_label", "review_decision_label", "ruling_seq")) { cat("\n", c, ":\n"); writeLines(paste(" ", x[[c]])) }
cat("\nspecialty example:\n"); writeLines(b$raw_codes_label[grepl("B117", b$raw_codes_label)][1])
