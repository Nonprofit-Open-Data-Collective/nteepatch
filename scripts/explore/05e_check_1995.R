suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb())
print(dbGetQuery(con, "
  SELECT length(ntee_code_raw) len, split_part(nteev2,'-',1)='UNU' AND split_part(nteev2,'-',2)<>'Z99' unu_with_code,
         count(*) n, any_value(ntee_code_raw) ex_raw, any_value(nteev2) ex_v2
  FROM read_csv('D:/BMF_NTEE_AUDIT/data/nccs_processed_legacy/bmf_legacy_1995_08_processed.csv', all_varchar=true)
  GROUP BY ALL ORDER BY 1, 2"))
print(dbGetQuery(con, "
  SELECT ntee_code_raw, nteev2, count(*) n
  FROM read_csv('D:/BMF_NTEE_AUDIT/data/nccs_processed_legacy/bmf_legacy_1995_08_processed.csv', all_varchar=true)
  WHERE nteev2 LIKE 'UNU-%' AND nteev2 NOT LIKE 'UNU-Z99-%' GROUP BY ALL ORDER BY n DESC LIMIT 10"))
dbDisconnect(con, shutdown = TRUE)
