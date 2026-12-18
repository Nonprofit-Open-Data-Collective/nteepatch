# Compare fiscal::get_nteev2() (fiscal/R/panel-nteev2.R) with the nteev2 values
# NCCS publishes (which panel990 consumes), for every distinct raw NTEE code.
suppressPackageStartupMessages({ library(DBI); library(duckdb); library(dplyr); library(stringr) })
source("C:/Users/jlecy/Dropbox/00 - URBAN/00-GITHUB/fiscal/R/panel-nteev2.R")
con <- dbConnect(duckdb())   # in-memory; reads CSVs directly
D <- "D:/BMF_NTEE_AUDIT/data"
files <- c(processed_current_2026_07 = file.path(D, "nccs_processed_current/bmf_2026_07_processed.csv"),
           processed_legacy_2022_08  = file.path(D, "nccs_processed_legacy/bmf_legacy_2022_08_processed.csv"),
           processed_legacy_2010_01  = file.path(D, "nccs_processed_legacy/bmf_legacy_2010_01_processed.csv"),
           unified                   = file.path(D, "unified/bmf_unified.csv"))
res <- lapply(names(files), function(nm) {
  d <- dbGetQuery(con, sprintf("SELECT ntee_code_raw, ntee_code_clean, nteev2, count(*) n
                                FROM read_csv('%s', all_varchar=true) GROUP BY ALL", files[[nm]]))
  d$source <- nm; d })
d <- bind_rows(res)
raw <- ifelse(is.na(d$ntee_code_raw), "", d$ntee_code_raw)
d$fiscal_nteev2 <- get_nteev2(raw)
d$fiscal_clean  <- get_clean_ntee(raw)
d$nccs_nteev2   <- toupper(trimws(d$nteev2))
d$match <- d$fiscal_nteev2 == d$nccs_nteev2
d$part_mismatch <- with(d, ifelse(match, "match", paste0(
  ifelse(substr(fiscal_nteev2,1,3) != substr(nccs_nteev2,1,3), "industry ", ""),
  ifelse(str_split_i(fiscal_nteev2,"-",2) != str_split_i(nccs_nteev2,"-",2), "code ", ""),
  ifelse(str_split_i(fiscal_nteev2,"-",3) != str_split_i(nccs_nteev2,"-",3), "orgtype", ""))))
summ <- d %>% group_by(source) %>% summarise(n_rows = sum(n), n_distinct_raw = n(),
          pct_rows_match = round(100 * sum(n[match]) / sum(n), 3), n_rows_mismatch = sum(n[!match]))
print(as.data.frame(summ))
cat("\nMismatch type (rows):\n"); print(as.data.frame(d %>% filter(!match) %>% count(source, part_mismatch, wt = n) %>% arrange(source, -n)))
mm <- d %>% filter(!match) %>% group_by(source) %>% arrange(-n) %>% slice_head(n = 15) %>%
  select(source, ntee_code_raw, ntee_code_clean, nccs_nteev2, fiscal_nteev2, n)
cat("\nTop mismatches by source:\n"); print(as.data.frame(mm), row.names = FALSE)
write.csv(d %>% arrange(source, match, -n), "D:/BMF_NTEE_AUDIT/output/24_nteev2_fiscal_vs_nccs.csv", row.names = FALSE, na = "")
# edge cases from the raw forms seen in the BMF
edge <- c("B29","B0129","B8443","B8340","B11","B0143","E0521","A6B","B24Z","P200","B832","X012","P0","O50,T","Z99","", NA, "A1240","I0360")
print(data.frame(raw = edge, clean = get_clean_ntee(ifelse(is.na(edge), "", edge)), nteev2 = get_nteev2(ifelse(is.na(edge), "", edge))), row.names = FALSE)
dbDisconnect(con, shutdown = TRUE)
