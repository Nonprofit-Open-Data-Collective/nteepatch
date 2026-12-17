# 21_cat3_merge.R: merge and validate the category 3 mission reviews (cat3_v1/reviewed_batch_NN.csv)
# into output/mission_review/reviewed_cat3.csv, which 19_ntee_best.R reads.
# Checks: every input EIN reviewed once, codes in the NTEE lookup (or x00), types valid.
ROOT <- "D:/BMF_NTEE_AUDIT"; DIR <- file.path(ROOT, "output/mission_review/cat3_v1")
REVIEWER <- "claude-subagent cat3-v1 2026-12-16"
inp <- do.call(rbind, lapply(Sys.glob(file.path(DIR, "batch_*.csv")), read.csv, colClasses = "character"))
rev <- do.call(rbind, lapply(Sys.glob(file.path(DIR, "reviewed_batch_*.csv")), function(f) {
  d <- read.csv(f, colClasses = "character", strip.white = TRUE); d$file <- basename(f); d }))
lk <- read.csv(file.path(ROOT, "reference/lookups/ntee_code.csv"), colClasses = "character")$ntee_code
valid_codes <- c(lk, paste0(LETTERS[1:25], "00"))

rev$proposed_code <- toupper(trimws(rev$proposed_code)); rev$proposed_type <- toupper(trimws(rev$proposed_type))
rev$confidence <- tolower(trimws(rev$confidence))
cat("input rows", nrow(inp), "| reviewed rows", nrow(rev), "| duplicated EINs", sum(duplicated(rev$ein2)),
    "| missing EINs", sum(!inp$ein2 %in% rev$ein2), "| unknown EINs", sum(!rev$ein2 %in% inp$ein2), "\n")
rev <- rev[!duplicated(rev$ein2) & rev$ein2 %in% inp$ein2, ]

# common codes (x01-x19) written as the code: move them to the type and use x00
cc <- grepl("^[A-Z](0[1-9]|1[0-9])$", rev$proposed_code)
cmap <- c("01" = "AA", "02" = "MT", "03" = "PA", "05" = "RP", "11" = "MS", "12" = "MM", "19" = "NS")
d23 <- substr(rev$proposed_code, 2, 3)
rev$proposed_type[cc] <- ifelse(is.na(cmap[d23[cc]]), rev$proposed_type[cc], cmap[d23[cc]])
rev$proposed_code[cc] <- paste0(substr(rev$proposed_code[cc], 1, 1), "00")
cat("common codes moved to type:", sum(cc), "\n")

# harmonize choices the batches made differently (brief errors: Y50 is Cemeteries, credit unions are W61)
nm <- toupper(inp$org_name[match(rev$ein2, inp$ein2)])
fix <- rev$proposed_code == "Q00" & grepl("CREDIT UNION", nm)
rev$proposed_code[fix] <- "W61"; cat("credit unions Q00 -> W61:", sum(fix), "\n")
fix <- rev$proposed_code == "Y50" & !grepl("CEMETER|BURIAL|MEMORIAL PARK|GRAVE", nm)
cat("Y50 on non-cemetery names (for review):", sum(fix), "\n"); if (any(fix)) print(head(data.frame(nm = nm[fix], notes = rev$notes[fix]), 10))
# 501(c)(8) fraternal beneficiary societies are Y41; Y42 is 501(c)(10) domestic fraternal
sub <- inp$subsection[match(rev$ein2, inp$ein2)]
fix <- rev$proposed_code == "Y42" & sub %in% "08"
rev$proposed_code[fix] <- "Y41"; cat("501(c)(8) Y42 -> Y41:", sum(fix), "\n")
# Parent Booster USA chapters with no program named: one consistent answer (B94 parent group, low)
fix <- grepl("^PARENT BOOSTER", nm) & rev$confidence %in% c("low", "none")
rev$proposed_code[fix] <- "B94"; rev$proposed_type[fix] <- "RG"; rev$confidence[fix] <- "low"
rev$notes[fix] <- "Parent Booster USA chapter; program not named"
cat("Parent Booster USA low/none -> B94 low:", sum(fix), "\n")

bad_code <- rev$proposed_code != "" & !rev$proposed_code %in% valid_codes
cat("codes not in lookup (set to none):", sum(bad_code), "\n"); if (any(bad_code)) print(head(rev[bad_code, c("ein2","proposed_code","notes")], 15))
rev$notes[bad_code] <- paste0("invalid code ", rev$proposed_code[bad_code], " dropped; ", rev$notes[bad_code])
rev$proposed_code[bad_code] <- ""; rev$confidence[bad_code] <- "none"
rev$proposed_code[rev$proposed_code == "Z99"] <- ""
rev$proposed_type[!rev$proposed_type %in% c("RG","AA","MT","PA","RP","MS","MM","NS")] <- "RG"
rev$confidence[rev$proposed_code == ""] <- "none"
rev$confidence[!rev$confidence %in% c("high","medium","low","none")] <- "low"
rev$reviewer <- REVIEWER

out <- merge(inp, rev[, c("ein2","proposed_code","proposed_type","confidence","notes","reviewer")], by = "ein2", all.x = TRUE)
write.csv(out, file.path(ROOT, "output/mission_review/reviewed_cat3.csv"), row.names = FALSE, na = "")
cat("\nby confidence\n"); print(table(out$confidence, useNA = "ifany"))
cat("\nby major group\n"); print(sort(table(substr(out$proposed_code[out$proposed_code != ""], 1, 1)), decreasing = TRUE))
cat("\nby type\n"); print(table(out$proposed_type[out$proposed_code != ""]))
