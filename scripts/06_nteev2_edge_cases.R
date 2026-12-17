# 06_nteev2_edge_cases.R
# Run NCCS transform_ntee_code() (nccs-data-bmf @ d85bc47, legacy_mode = TRUE)
# and fiscal::get_nteev2() on every distinct raw NTEE code observed, plus the
# NCCS crosswalk codes and synthetic edge cases; classify by rule category.
suppressPackageStartupMessages({ library(data.table); library(dplyr); library(stringr) })
source("D:/BMF_NTEE_AUDIT/reference/nccs-data-bmf-d85bc47/transform_ntee_code.R")
fiscal <- new.env(); sys.source("C:/Users/jlecy/Dropbox/00 - URBAN/00-GITHUB/fiscal/R/panel-nteev2.R", envir = fiscal)
L <- "D:/BMF_NTEE_AUDIT/reference/lookups/"
lk <- function(f) fread(paste0(L, f), colClasses = "character")
lookups <- list(ntee_code = lk("ntee_code.csv"), major = lk("ntee_code_major_group.csv"),
                common = lk("ntee_common_code.csv"), sub = lk("nteev2_subsector.csv"), xw = lk("ntee_legacy_5char.csv"))

# frequencies of raw codes in sampled published files (from 05_compare)
obs <- fread("D:/BMF_NTEE_AUDIT/output/24_nteev2_fiscal_vs_nccs.csv", colClasses = "character")
obs[, n := as.numeric(n)]; obs[is.na(ntee_code_raw), ntee_code_raw := ""]
freq <- dcast(obs[, .(n = sum(n)), by = .(raw = ntee_code_raw, source)], raw ~ source, value.var = "n", fill = 0)
synthetic <- c("B43","E22","B11","B04","B07","B15","B112","B117","I036","X012","B430","B24Z","P82Z","P200","B832","E220",
               "A6B","A6B0","A6BZ","B0143","B1143","E1120","A0120","S0241","A1240","I0360","B4310","T00Z","B71Z","P72","P2C",
               "P","P0","O5","O50,T","Z99","Z","", " b43 ","123","B43.","B4","X20Z")
codes <- unique(c(freq$raw, lookups$xw$NTEE, synthetic))

dt <- data.table(ein = seq_along(codes), NTEE_CD = codes)
nccs <- suppressWarnings(suppressMessages(transform_ntee_code(dt,
          ntee_code_lookup = lookups$ntee_code, ntee_major_group_lookup = lookups$major,
          ntee_common_code_lookup = lookups$common, nteev2_subsector_lookup = lookups$sub,
          ntee_legacy_5char_lookup = lookups$xw, input_ntee_col = "NTEE_CD", year = "2026",
          write_scd = FALSE, legacy_mode = TRUE)))
res <- data.table(raw = codes, nccs_clean = nccs$ntee_code_clean, nccs_nteev2 = nccs$nteev2)
res[, fiscal_clean := fiscal$get_clean_ntee(raw)]
res[, fiscal_nteev2 := fiscal$get_nteev2(raw)]
res[, same := nccs_nteev2 == fiscal_nteev2]

# rule categories
u <- toupper(trimws(res$raw)); len <- nchar(u); d23 <- suppressWarnings(as.integer(substr(u, 2, 3)))
spec <- !is.na(d23) & d23 >= 1 & d23 <= 19
valid3 <- substr(u, 1, 3) %in% lookups$ntee_code$ntee_code
res[, category := fcase(
  u == "", "13 blank / missing",
  grepl("[^A-Z0-9]", u), "12 punctuation in code",
  !grepl("^[A-Z]", u), "17 first character not a letter",
  len <= 2, "11 one- or two-character stub",
  len == 3 & u %in% c("B40","B41","B42","B43","B50","E20","E21","E22","E24"), "16 3-char university / hospital",
  len == 3 & spec & !(sprintf("%02d", d23) %in% c("01","02","03","05","11","12","19")), "15 3-char undefined common code (04,06-10,13-18)",
  len == 3 & !valid3, "09 3-char not in NCCS lookup",
  len == 3, "00 3-char valid (baseline)",
  len == 4 & spec, "03 4-char specialty (digits 2-3 in 01-19)",
  len == 4 & !valid3, "10 4-char whose first 3 are not a valid code",
  len == 4 & grepl("[A-Z]$", u), "02 4-char valid + letter modifier",
  len == 4, "01 4-char valid + digit modifier",
  len == 5 & spec & u %in% lookups$xw$NTEE & substr(u,1,1) %in% c("B","E") & paste0(substr(u,1,1), substr(u,4,5)) %in% c("B40","B41","B42","B43","B50","E20","E21","E22","E24"),
    "06 5-char specialty pointing at university / hospital",
  len == 5 & u %in% lookups$xw$NTEE, "05 5-char in NCCS crosswalk",
  len == 5 & spec, "07 5-char specialty not in crosswalk",
  len == 5, "08 5-char non-specialty",
  default = "18 other (6+ chars)")]
res <- merge(res, freq, by = "raw", all.x = TRUE); for (c in setdiff(names(freq), "raw")) set(res, which(is.na(res[[c]])), c, 0)
res[, rows_sampled := rowSums(.SD), .SDcols = setdiff(names(freq), "raw")]
res[, in_nccs_crosswalk := u %in% lookups$xw$NTEE]
setorder(res, category, -rows_sampled)
fwrite(res, "D:/BMF_NTEE_AUDIT/output/26_nteev2_edge_cases_all_codes.csv")

summ <- res[, .(n_codes = .N, n_codes_differ = sum(!same), rows_sampled = sum(rows_sampled),
                rows_differ = sum(rows_sampled[!same])), by = category][order(category)]
print(summ)
ex <- res[, head(.SD[order(same, -rows_sampled)], 6), by = category][, .(category, raw, nccs_nteev2, fiscal_nteev2, same, rows_sampled)]
print(ex, nrows = 200)
fwrite(ex, "D:/BMF_NTEE_AUDIT/output/26_nteev2_edge_cases_examples.csv")
