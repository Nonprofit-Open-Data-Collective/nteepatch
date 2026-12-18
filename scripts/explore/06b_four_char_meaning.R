# What does the 4th character of a 4-char specialty code mean?
# In raw legacy files NCCS stored NTEECC (often 4-char) next to NTEEFINAL (often 5-char).
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb())
for (v in c("2005-07", "2015-07", "2022-08")) {
  f <- sprintf("D:/BMF_NTEE_AUDIT/data/raw_nccs_legacy/BMF-%s-501CX-NONPROFIT-PX.csv", v)
  cat("\n=====", v, "\n")
  print(dbGetQuery(con, sprintf("
  WITH r AS (SELECT upper(trim(NTEECC)) cc, upper(trim(NTEEFINAL)) fin FROM read_csv('%s', all_varchar=true, strict_mode=false, null_padding=true)
             WHERE length(trim(NTEECC)) = 4 AND regexp_matches(NTEECC, '^[A-Z](0[1-9]|1[0-9])'))
  SELECT count(*) n_4char_specialty_cc,
    round(100*avg((length(fin)=5)::INT),1) pct_final_5char,
    round(100*avg((fin LIKE cc || '%%')::INT),1) pct_final_starts_with_cc,
    round(100*avg((substr(fin,4,1) = substr(cc,4,1))::INT),1) pct_pos4_same,
    round(100*avg((fin = cc || '0')::INT),1) pct_final_eq_cc_plus_0,
    round(100*avg((length(fin)=3 AND fin = substr(cc,1,3))::INT),1) pct_final_eq_first3
  FROM r", f)))
  print(dbGetQuery(con, sprintf("
  SELECT upper(trim(NTEECC)) cc, upper(trim(NTEEFINAL)) fin, count(*) n FROM read_csv('%s', all_varchar=true, strict_mode=false, null_padding=true)
  WHERE length(trim(NTEECC)) = 4 AND regexp_matches(NTEECC, '^[A-Z](0[1-9]|1[0-9])') GROUP BY ALL ORDER BY n DESC LIMIT 12", f)))
}
dbDisconnect(con, shutdown = TRUE)
