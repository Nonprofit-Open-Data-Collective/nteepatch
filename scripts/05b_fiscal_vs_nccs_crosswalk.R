# fiscal::get_nteev2() vs the official NCCS lookup ntee_legacy_5char.csv (NTEE -> NTEE2)
suppressPackageStartupMessages({ library(dplyr); library(stringr) })
source("C:/Users/jlecy/Dropbox/00 - URBAN/00-GITHUB/fiscal/R/panel-nteev2.R")
x <- read.csv("D:/BMF_NTEE_AUDIT/reference/lookups/ntee_legacy_5char.csv", colClasses = "character")
x$fiscal <- get_nteev2(x$NTEE)
x$part <- with(x, ifelse(fiscal == NTEE2, "match", paste0(
  ifelse(str_split_i(fiscal,"-",1) != str_split_i(NTEE2,"-",1), "industry ", ""),
  ifelse(str_split_i(fiscal,"-",2) != str_split_i(NTEE2,"-",2), "code ", ""),
  ifelse(str_split_i(fiscal,"-",3) != str_split_i(NTEE2,"-",3), "orgtype", ""))))
x$len <- nchar(x$NTEE)
print(x %>% count(len, part))
cat("\nAll mismatches:\n")
print(x %>% filter(part != "match") %>% select(NTEE, NTEE2, fiscal, part), row.names = FALSE)
write.csv(x, "D:/BMF_NTEE_AUDIT/output/25_nteev2_fiscal_vs_nccs_crosswalk.csv", row.names = FALSE)
