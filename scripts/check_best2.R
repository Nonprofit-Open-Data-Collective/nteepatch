suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb(), "D:/BMF_NTEE_AUDIT/bmf_ntee_audit.duckdb", read_only = TRUE)
q <- function(s) print(dbGetQuery(con, s), row.names = FALSE)
q("WITH p AS (SELECT b.ein2, b.category, b.nteev2, p.ntee_v2_orig nccs, p.ntee_irs FROM ntee_best b JOIN bmf_long p ON p.ein2=b.ein2 AND p.source_id='nccs_processed_current_2026_07' WHERE b.nteev2 IS NOT NULL AND b.category LIKE '1%')
   SELECT CASE WHEN nteev2=nccs THEN 'equal' WHEN nccs IS NULL THEN 'nccs missing' WHEN split_part(nteev2,'-',2)=split_part(nccs,'-',2) THEN 'same code, diff subsector/type'
     WHEN split_part(nccs,'-',2)='Z99' THEN 'nccs Z99' WHEN substr(split_part(nteev2,'-',2),1,1)=substr(split_part(nccs,'-',2),1,1) THEN 'same major' ELSE 'diff major' END k, count(*) n FROM p GROUP BY 1 ORDER BY 2 DESC")
q("SELECT b.nteev2, p.ntee_v2_orig nccs, count(*) n FROM ntee_best b JOIN bmf_long p ON p.ein2=b.ein2 AND p.source_id='nccs_processed_current_2026_07'
   WHERE b.category LIKE '1%' AND b.nteev2<>p.ntee_v2_orig AND split_part(b.nteev2,'-',2)=split_part(p.ntee_v2_orig,'-',2) GROUP BY ALL ORDER BY n DESC LIMIT 8")
dbDisconnect(con, shutdown = TRUE)
