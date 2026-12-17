# 13_build_xwalks.R
# Writes the two crosswalks read by nteev2_clean.R:
#   reference/xwalk/ntee_code_xwalk.csv  raw code -> NTEE code (typos, retired codes, chapter families)
#   reference/xwalk/ntee_ein_xwalk.csv   EIN (+ raw code, or * = any ambiguous code) -> NTEE code
# Every row says how it was decided (method), on what evidence, with what confidence, and by whom.
# The EIN crosswalk comes from the reviewer bundle (ein_bundle); mechanical results that
# nteev2_clean() reproduces on its own (padding, x00 fallback, code rules) are left out.
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; XW <- file.path(ROOT, "reference/xwalk"); dir.create(XW, showWarnings = FALSE)
TODAY <- "2026-12-16"

code_xw <- data.frame(
  raw_code = c("052", "X26", "N5XC", "P2C", "X2", "W64", "E66Z", "O5", "B2", "P72"),
  ntee_code = c("O52", "K26", "N50", "P40", "X20", "N64", "E03", "O50", "B20", "P70"),
  org_type = c(NA, NA, NA, NA, NA, NA, "PA", NA, NA, NA),
  method = c("typo: letter O keyed as zero", "typo: wrong major letter", "chapter family", "chapter family",
             "truncated stub", "typo: wrong major letter", "chapter family", "truncated stub", "truncated stub",
             "undocumented IRS code"),
  evidence = c("14/14 orgs are Ohio State University 4-H clubs; 3,279 sibling EINs carry O52",
               "20/20 orgs are Ohio beekeepers associations",
               "62/62 doll collector clubs (UFDC) + 1 train club; legacy coded 49 of them N50",
               "265/278 named MOMS CLUB; legacy split P40 194 / P20 89",
               "~90% churches", "~85% Indiana youth soccer clubs",
               "63/79 American Association of Pharmaceutical Scientists chapters + pharmacy associations",
               "9 EINs, pad with 0", "7 EINs, pad with 0",
               "515 EINs; ~90% supervised/sober/transitional residences; IRS still assigns it 2023-2026; NCCS legacy mapped 146 to P70; ~65% exact"),
  confidence = c("high", "high", "high", "high", "high", "medium", "medium", "high", "high", "medium"),
  reviewed_by = "claude-subagent mission review; pending human review",
  review_date = TODAY, stringsAsFactors = FALSE)
write.csv(code_xw, file.path(XW, "ntee_code_xwalk.csv"), row.names = FALSE, na = "")

con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"), read_only = TRUE)
ein_xw <- dbGetQuery(con, "
SELECT ein2,
  CASE WHEN best_basis = 'mission review' THEN '*' ELSE latest_ambiguous_code END raw_code,
  best_guess ntee_code,
  CASE WHEN best_basis = 'mission review' THEN review_type END org_type,
  best_basis AS method,
  candidates AS evidence,
  best_confidence AS confidence,
  coalesce(reviewer, CASE WHEN best_basis = 'mission review' THEN 'claude-subagent mission review' ELSE 'auto: evidence ladder' END) reviewed_by,
  coalesce(reviewed_at, '2026-12-16') review_date,
  bundle_version
FROM ein_bundle
WHERE best_basis NOT IN ('padding', 'fallback', 'code-level crosswalk') AND best_guess IS NOT NULL
ORDER BY ein2")
dbDisconnect(con, shutdown = TRUE)
write.csv(ein_xw, file.path(XW, "ntee_ein_xwalk.csv"), row.names = FALSE, na = "")
cat("code crosswalk:", nrow(code_xw), "rows\nEIN crosswalk:", nrow(ein_xw), "rows\n")
print(table(ein_xw$method, ein_xw$confidence))
