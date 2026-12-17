# 03_build_long.R
# Build `bmf_long`: one row per (source file, EIN) with a common set of fields
# mapped from each source table's own column names (see `field_map` below).
# Each source table is mapped individually using its column list in
# `source_columns`, so schema drift across vintages is handled per file and the
# mapping actually used is recorded in `bmf_long_mapping`.
#
# Standardized NTEE fields (all VARCHAR, NULL when missing / placeholder):
#   ntee_irs        IRS NTEE_CD as published by the IRS (raw IRS monthly, IRS current,
#                   ntee_code_raw in NCCS processed CURRENT + unified rows from modern vintages)
#   ntee_nccs_cc    legacy NCCS NTEECC (NCCS core code on legacy files)
#   ntee_nccs_final legacy NCCS NTEEFINAL (NCCS augmented / final code)
#   ntee_nccs_clean NCCS processed ntee_code_clean (3-char standardized)
#   ntee_v2         NCCS NTEE-V2 code (e.g. EDU-B11-MS)
#   ntee_legacy_raw ntee_code_raw in NCCS processed LEGACY files (harmonized from legacy)
#   ntee_src        legacy NTEESRC (source flag for the NCCS code), when present
# Codes are upper-cased, trimmed, punctuation removed; empty strings and
# placeholders (UNDEFINED, INVALID, NA, NULL, 0, 000) become NULL.
# Every NTEE field ALSO has a <field>_orig column holding the value exactly as
# published (e.g. 'O50,T', 'P0', 'A1240', 'UNDEFINED'), so no information is lost.
#
# Run:  Rscript D:/BMF_NTEE_AUDIT/scripts/03_build_long.R

suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
on.exit(dbDisconnect(con, shutdown = TRUE))
dbExecute(con, sprintf("SET temp_directory='%s'", file.path(ROOT, "tmp")))
dbExecute(con, "SET memory_limit='24GB'")
dbExecute(con, "SET preserve_insertion_order=false")

# ---- helper macros ---------------------------------------------------------
dbExecute(con, "
CREATE OR REPLACE MACRO std_txt(x) AS nullif(trim(CAST(x AS VARCHAR)), '');
-- keep the part before any comma ('O50,T' -> 'O50'), drop punctuation/space, upper-case
CREATE OR REPLACE MACRO ntee_strip(x) AS upper(regexp_replace(split_part(coalesce(CAST(x AS VARCHAR), ''), ',', 1), '[^A-Za-z0-9]', '', 'g'));
CREATE OR REPLACE MACRO std_ntee(x) AS (
  CASE WHEN ntee_strip(x) IN ('', 'UNDEFINED', 'INVALID', 'NA', 'NAN', 'NULL', 'NONE', '0', '00', '000')
       THEN NULL ELSE ntee_strip(x) END);
-- 3-character NTEE core (letter + 2 chars, e.g. B43, A6B); NULL if malformed
CREATE OR REPLACE MACRO ntee3(x) AS (
  CASE WHEN regexp_matches(coalesce(x, ''), '^[A-Z][0-9][0-9A-Z]') THEN substr(x, 1, 3) END);
-- NTEE major group letter (A-Z) when the code starts with a letter
CREATE OR REPLACE MACRO ntee_major(x) AS (CASE WHEN regexp_matches(coalesce(x, ''), '^[A-Z]') THEN substr(x, 1, 1) END);
CREATE OR REPLACE MACRO std_nteev2(x) AS (
  CASE WHEN upper(trim(coalesce(CAST(x AS VARCHAR), ''))) IN ('', 'UNDEFINED', 'INVALID', 'NA')
       THEN NULL ELSE upper(trim(CAST(x AS VARCHAR))) END);
CREATE OR REPLACE MACRO ein9(x) AS (
  CASE WHEN length(regexp_replace(coalesce(CAST(x AS VARCHAR), ''), '[^0-9]', '', 'g')) BETWEEN 1 AND 9
       THEN lpad(regexp_replace(CAST(x AS VARCHAR), '[^0-9]', '', 'g'), 9, '0') END);
CREATE OR REPLACE MACRO ein2(x) AS ('EIN-' || substr(ein9(x), 1, 2) || '-' || substr(ein9(x), 3, 7));
CREATE OR REPLACE MACRO std_num(x) AS TRY_CAST(nullif(regexp_replace(trim(CAST(x AS VARCHAR)), '[$,]', '', 'g'), '') AS DOUBLE);
CREATE OR REPLACE MACRO std_subsec(x) AS (
  CASE WHEN regexp_matches(trim(coalesce(CAST(x AS VARCHAR), '')), '^[0-9]+$')
       THEN lpad(CAST(CAST(trim(CAST(x AS VARCHAR)) AS INTEGER) AS VARCHAR), 2, '0')
       ELSE std_txt(x) END);
")

# ---- field map: candidate source columns (case-insensitive), first match wins
field_map <- list(
  ein             = c("EIN", "ein"),
  org_name        = c("NAME", "org_name_raw"),
  subsection      = c("SUBSECTION", "SUBSECCD", "subsection_code"),
  revenue_amt     = c("REVENUE_AMT", "revenue_amount", "CTOTREV"),
  income_amt      = c("INCOME_AMT", "income_amount", "INCOME"),
  assets_amt      = c("ASSET_AMT", "asset_amount", "ASSETS"),
  state           = c("STATE", "org_addr_state"),
  activity_codes  = c("ACTIVITY", "activity_code", "ACTIV1"),
  ntee_irs        = c("NTEE_CD"),
  ntee_nccs_cc    = c("NTEECC"),   # processed-legacy ntee_code_raw == NTEECC (verified 100% on 2015-07)
  ntee_nccs_final = c("NTEEFINAL"),
  ntee_nccs_clean = c("ntee_code_clean"),
  ntee_v2         = c("nteev2"),
  ntee_src        = c("NTEESRC")
)
# ntee_code_raw means "IRS NTEE_CD" in modern (2023+) processed files but a
# harmonized legacy code in processed-legacy files; map it accordingly.
raw_col_target <- c(nccs_processed_current = "ntee_irs", nccs_processed_legacy = "ntee_nccs_cc",
                    unified = "ntee_unified_raw")

std_expr <- function(field, col) {
  is_ntee <- field %in% ntee_fields
  if (is.na(col)) {
    if (field == "ein") return("NULL::VARCHAR AS ein9, NULL::VARCHAR AS ein2")
    out <- sprintf("NULL::%s AS %s", if (grepl("_amt$", field)) "DOUBLE" else "VARCHAR", field)
    if (is_ntee) out <- paste0(out, sprintf(", NULL::VARCHAR AS %s_orig", field))
    return(out)
  }
  c <- sprintf('"%s"', col)
  std <- switch(field,
    ein = sprintf("ein9(%s) AS ein9, ein2(%s) AS ein2", c, c),
    subsection = sprintf("std_subsec(%s) AS subsection", c),
    revenue_amt = , income_amt = , assets_amt = sprintf("std_num(%s) AS %s", c, field),
    ntee_v2 = sprintf("std_nteev2(%s) AS %s", c, field),
    ntee_irs = , ntee_nccs_cc = , ntee_nccs_final = , ntee_nccs_clean = , ntee_unified_raw =
      sprintf("std_ntee(%s) AS %s", c, field),
    sprintf("std_txt(%s) AS %s", c, field))
  # NTEE fields: also keep the value verbatim as published (no trimming / casing)
  if (is_ntee) std <- paste0(std, sprintf(", CAST(%s AS VARCHAR) AS %s_orig", c, field))
  std
}
ntee_fields <- c("ntee_irs", "ntee_nccs_cc", "ntee_nccs_final", "ntee_nccs_clean", "ntee_v2", "ntee_src", "ntee_unified_raw")

srcs <- dbGetQuery(con, "SELECT source_id, family, vintage_ym FROM sources
                         WHERE family NOT IN ('unified_geocoded', 'ntee_resolved_crosswalk') ORDER BY family, vintage_ym")
cols <- dbGetQuery(con, "SELECT source_id, column_name FROM source_columns")

fields <- c(names(field_map), "ntee_unified_raw")
dbExecute(con, "DROP TABLE IF EXISTS bmf_long")
dbExecute(con, "DROP TABLE IF EXISTS bmf_long_mapping")
dbExecute(con, "CREATE TABLE bmf_long_mapping (source_id VARCHAR, field VARCHAR, source_column VARCHAR)")

for (i in seq_len(nrow(srcs))) {
  s <- srcs[i, ]
  have <- cols$column_name[cols$source_id == s$source_id]
  pick <- function(cands) { m <- have[match(toupper(cands), toupper(have))]; m <- m[!is.na(m)]; if (length(m)) m[1] else NA_character_ }
  chosen <- vapply(field_map, pick, character(1))
  chosen["ntee_unified_raw"] <- NA_character_
  if (s$family %in% names(raw_col_target)) chosen[raw_col_target[[s$family]]] <- pick("ntee_code_raw")
  sel <- vapply(fields, function(f) std_expr(f, chosen[[f]]), character(1))
  vint <- if (s$family == "unified" && !is.na(pick("bmf_vintage_ym")))
            sprintf("std_txt(\"%s\")", pick("bmf_vintage_ym")) else sprintf("'%s'", s$vintage_ym)
  sql <- sprintf("SELECT '%s' AS source_id, '%s' AS family, %s AS vintage_ym, %s FROM src.\"%s\"",
                 s$source_id, s$family, vint, paste(sel, collapse = ", "), s$source_id)
  if (i == 1) dbExecute(con, paste("CREATE TABLE bmf_long AS", sql)) else dbExecute(con, paste("INSERT INTO bmf_long", sql))
  dbAppendTable(con, "bmf_long_mapping", data.frame(source_id = s$source_id, field = names(chosen), source_column = unname(chosen)))
  cat(sprintf("%-42s mapped %d/%d fields\n", s$source_id, sum(!is.na(chosen)), length(chosen)))
}

# vintage helpers + unified: normalise 'YYYY_MM'/'YYYYMM' forms to 'YYYY-MM'
dbExecute(con, "UPDATE bmf_long SET vintage_ym = substr(regexp_replace(vintage_ym, '[^0-9]', '', 'g'), 1, 4) || '-' ||
                                                 substr(regexp_replace(vintage_ym, '[^0-9]', '', 'g'), 5, 2)
                WHERE vintage_ym IS NOT NULL AND NOT regexp_matches(vintage_ym, '^[0-9]{4}-[0-9]{2}$')")
dbExecute(con, "ALTER TABLE bmf_long ADD COLUMN vintage_year INTEGER")
dbExecute(con, "UPDATE bmf_long SET vintage_year = TRY_CAST(substr(vintage_ym, 1, 4) AS INTEGER)")
cat("bmf_long rows:", dbGetQuery(con, "SELECT count(*) n FROM bmf_long")$n, "\n")

# ---- standardized NTEE view: 3-char core + major group for every NTEE version
dbExecute(con, "
CREATE OR REPLACE VIEW bmf_long_ntee AS
SELECT *,
  ntee3(ntee_irs)        AS ntee3_irs,        ntee_major(ntee_irs)        AS ntee_major_irs,
  ntee3(ntee_nccs_cc)    AS ntee3_nccs_cc,    ntee_major(ntee_nccs_cc)    AS ntee_major_nccs_cc,
  ntee3(ntee_nccs_final) AS ntee3_nccs_final, ntee_major(ntee_nccs_final) AS ntee_major_nccs_final,
  ntee3(ntee_nccs_clean) AS ntee3_nccs_clean,
  ntee3(ntee_unified_raw) AS ntee3_unified,
  split_part(ntee_v2, '-', 1) AS ntee_v2_subsector, split_part(ntee_v2, '-', 2) AS ntee_v2_code,
  coalesce(ntee3(ntee_irs), ntee3(ntee_nccs_final), ntee3(ntee_nccs_cc), ntee3(ntee_nccs_clean), ntee3(ntee_unified_raw)) AS ntee3_any
FROM bmf_long")
