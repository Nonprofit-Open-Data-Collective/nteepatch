# 14_test_nteev2_clean.R
# (1) edge-case unit tests for nteev2_clean(); (2) run on two real vintages and compare with
# the NTEE-V2 NCCS published for the same EINs and months.
source("D:/BMF_NTEE_AUDIT/scripts/nteev2_clean.R")
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
OUT <- "D:/BMF_NTEE_AUDIT/output"

# ---- 1. unit tests ---------------------------------------------------------------------
t <- read.csv(text = "
input,source_type,companion,expected,why
B20,irs,,EDU-B20-RG,valid code
B11,irs,,EDU-B00-MS,3-char common code -> x00
B20Z,irs,,EDU-B20-RG,valid + 4th char dropped
B117,legacy_nteecc,B1170,EDU-B70-MS,4-char specialty + NTEEFINAL companion
S034,legacy_nteecc,S0341,PSB-S41-PA,companion beats padding (pad would give S40)
I0360,legacy_nteefinal,,HMS-I60-PA,5-char NTEEFINAL
B1143,legacy_nteefinal,,UNI-B43-MS,specialty org pointing at a university goes to UNI
E112,irs,,HOS-E20-MS,4-char specialty padded -> hospital
B110,irs,,EDU-B00-MS,padding invalid (B10) -> x00 keeps type
P72,irs,,HMS-P70-RG,code crosswalk (undocumented IRS code)
052,irs,,HMS-O52-RG,code crosswalk (letter O keyed as zero)
X26,irs,,ENV-K26-RG,code crosswalk (beekeepers) -- K is HMS
O5O,irs,,HMS-O50-RG,letter O read as zero
X2,irs,,REL-X20-RG,stub via code crosswalk
P8,irs,,HMS-P80-RG,stub padded
E66Z,irs,,HEL-E00-PA,code crosswalk to common code E03 -> x00 type PA
B04,irs,,EDU-B00-RG,undefined common code -> x00
Z03,legacy_nteecc,,UNU-Z99-RG,legacy Z0x placeholder
Z99,irs,,UNU-Z99-RG,unknown
\"B20,\",irs,,EDU-B20-RG,punctuation stripped
Q72,irs,,UNU-Z99-RG,unresolved invalid code
,irs,,,missing stays missing
", colClasses = "character", na.strings = "")
t$expected[t$input == "X26"] <- "HMS-K26-RG"   # K (food/agriculture) is in I-P -> HMS
got <- character(nrow(t)); meth <- character(nrow(t))
for (i in seq_len(nrow(t))) {
  r <- nteev2_clean(t$input[i], t$source_type[i], companion = if (is.na(t$companion[i])) NULL else t$companion[i], ein_xwalk = NULL)
  got[i] <- r$nteev2; meth[i] <- r$resolution_method
}
t$got <- got; t$method <- meth; t$pass <- ifelse(is.na(t$expected), is.na(got), got %in% t$expected)
print(t[, c("input", "source_type", "companion", "expected", "got", "method", "pass")], row.names = FALSE)
cat(sum(t$pass), "/", nrow(t), "unit tests pass\n")

# ---- 2. real vintages vs NCCS published NTEE-V2 -----------------------------------------
con <- dbConnect(duckdb(), "D:/BMF_NTEE_AUDIT/bmf_ntee_audit.duckdb", read_only = TRUE)
leg <- dbGetQuery(con, "
SELECT r.ein2, r.ntee_nccs_cc_orig cc, r.ntee_nccs_final_orig fin, p.ntee_v2_orig nccs_nteev2
FROM bmf_long r LEFT JOIN bmf_long p ON p.ein2 = r.ein2 AND p.source_id = 'nccs_processed_legacy_2022_08'
WHERE r.source_id = 'raw_nccs_legacy_2022_08'")
irs <- dbGetQuery(con, "
SELECT r.ein2, r.ntee_irs_orig cd, p.ntee_v2_orig nccs_nteev2
FROM bmf_long r LEFT JOIN bmf_long p ON p.ein2 = r.ein2 AND p.source_id = 'nccs_processed_current_2026_07'
WHERE r.source_id = 'raw_irs_monthly_2026_07'")
dbDisconnect(con, shutdown = TRUE)

summ <- function(lab, r, nccs) {
  r$nccs <- nccs
  r$agree <- !is.na(r$nteev2) & !is.na(r$nccs) & r$nteev2 == r$nccs; r$present <- !is.na(r$nccs)
  m <- aggregate(cbind(n = 1, agree_nccs = agree, nccs_present = present) ~
                 resolution_method + resolution_confidence, data = transform(r, resolution_method = resolution_method), FUN = sum)
  m$pct_agree_nccs <- round(100 * m$agree_nccs / pmax(m$nccs_present, 1), 1)
  m <- m[order(-m$n), ]; m$source <- lab
  cat("\n==", lab, ":", nrow(r), "rows; agreement with NCCS nteev2:",
      round(100 * mean(r$nteev2[!is.na(nccs)] == nccs[!is.na(nccs)], na.rm = TRUE), 2), "%\n")
  print(m, row.names = FALSE); m
}
t0 <- Sys.time()
rl <- nteev2_clean(leg$cc, "legacy_nteecc", companion = leg$fin, ein = leg$ein2)
ri <- nteev2_clean(irs$cd, "irs", ein = irs$ein2)
cat("\nconverted", nrow(rl) + nrow(ri), "rows in", round(difftime(Sys.time(), t0, units = "secs")), "s\n")
a <- summ("legacy 2022-08 (NTEECC + NTEEFINAL)", rl, leg$nccs_nteev2)
b <- summ("IRS 2026-07", ri, irs$nccs_nteev2)
write.csv(rbind(a, b), file.path(OUT, "30_nteev2_clean_methods.csv"), row.names = FALSE)

# where we and NCCS disagree, by kind of difference (top patterns)
dis <- function(r, nccs) {
  d <- data.frame(ours = r$nteev2, nccs = nccs, method = r$resolution_method, raw = r$ntee_std)[!is.na(nccs) & r$nteev2 != nccs, ]
  d$diff <- ifelse(substr(d$ours, 1, 3) != substr(d$nccs, 1, 3) & substr(d$ours, 5, 7) == substr(d$nccs, 5, 7), "subsector only",
            ifelse(substr(d$ours, 5, 7) != substr(d$nccs, 5, 7) & substr(d$ours, 9, 10) == substr(d$nccs, 9, 10), "code",
            ifelse(substr(d$ours, 9, 10) != substr(d$nccs, 9, 10), "type (+maybe code)", "other")))
  x <- aggregate(n ~ method + diff, transform(d, n = 1), sum); x[order(-x$n), ]
}
cat("\n== disagreements, legacy\n"); print(head(dis(rl, leg$nccs_nteev2), 15), row.names = FALSE)
cat("\n== disagreements, IRS\n"); print(head(dis(ri, irs$nccs_nteev2), 15), row.names = FALSE)
