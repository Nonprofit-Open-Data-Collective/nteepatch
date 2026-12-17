suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb(), "D:/BMF_NTEE_AUDIT/bmf_ntee_audit.duckdb", read_only = TRUE)
pat <- function(tbl, col) {
  sql <- sprintf("SELECT CASE WHEN \"%s\" IS NULL THEN '<NULL>' WHEN trim(\"%s\")='' THEN '<blank>'
     ELSE regexp_replace(regexp_replace(upper(trim(\"%s\")),'[A-Z]','A','g'),'[0-9]','9','g') END pattern,
     count(*) n, any_value(\"%s\") example FROM src.\"%s\" GROUP BY 1 ORDER BY n DESC LIMIT 8", col, col, col, col, tbl)
  d <- dbGetQuery(con, sql); cat(sprintf("\n== %s.%s\n", tbl, col)); print(d, row.names = FALSE)
}
pat("raw_irs_monthly_2026_12", "NTEE_CD")
pat("raw_irs_monthly_2023_06", "NTEE_CD")
pat("raw_nccs_legacy_1995_08", "NTEECC"); pat("raw_nccs_legacy_1995_08", "nteeFinal"); pat("raw_nccs_legacy_1995_08", "NTEESRC")
pat("raw_nccs_legacy_2015_07", "NTEECC"); pat("raw_nccs_legacy_2015_07", "nteeFinal"); pat("raw_nccs_legacy_2015_07", "NTEESRC")
pat("raw_nccs_legacy_2022_08", "NTEECC"); pat("raw_nccs_legacy_2022_08", "NTEEFINAL")
pat("nccs_processed_legacy_2015_07", "ntee_code_raw"); pat("nccs_processed_legacy_2015_07", "ntee_code_clean"); pat("nccs_processed_legacy_2015_07", "nteev2")
pat("nccs_processed_current_2026_07", "ntee_code_raw"); pat("nccs_processed_current_2026_07", "ntee_code_clean")
pat("unified", "ntee_code_raw"); pat("unified", "bmf_vintage_ym")
cat("\n== NTEESRC values 2015_07\n"); print(dbGetQuery(con, "SELECT NTEESRC, count(*) n FROM src.raw_nccs_legacy_2015_07 GROUP BY 1 ORDER BY 2 DESC LIMIT 15"))
cat("\n== processed legacy ntee_code_raw vs raw NTEECC / nteeFinal (2015_07)\n")
print(dbGetQuery(con, "SELECT avg((upper(p.ntee_code_raw)=upper(r.NTEECC))::INT) eq_cc, avg((upper(p.ntee_code_raw)=upper(r.nteeFinal))::INT) eq_final, count(*) n
  FROM src.nccs_processed_legacy_2015_07 p JOIN src.raw_nccs_legacy_2015_07 r ON lpad(regexp_replace(p.ein,'[^0-9]','','g'),9,'0') = lpad(r.EIN,9,'0')"))
cat("\n== unified dup EINs\n"); print(dbGetQuery(con, "SELECT count(*) n, count(DISTINCT ein) ein FROM src.unified"))
dbDisconnect(con, shutdown = TRUE)
