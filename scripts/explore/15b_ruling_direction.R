suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb(), "D:/BMF_NTEE_AUDIT/bmf_ntee_audit.duckdb", read_only = TRUE)
d <- dbGetQuery(con, "
WITH c AS (SELECT r.*, TRY_CAST(substr(ruling_ym_first_seen,1,4) AS INT) y_first, TRY_CAST(substr(ruling_ym_latest,1,4) AS INT) y_latest,
             TRY_CAST(substr(first_vintage,1,4) AS INT) v_first
           FROM ruling_ein r WHERE n_distinct_year >= 2)
SELECT CASE WHEN ruling_ym_first_seen = ruling_ym_min THEN 'only moved later (min = first seen)'
            WHEN ruling_ym_latest = ruling_ym_min THEN 'moved earlier (min = latest)'
            ELSE 'mixed (min in the middle)' END direction,
  count(*) n_eins,
  count(*) FILTER (WHERE ruling_year < v_first - 20) n_min_20plus_yrs_before_first_file,
  round(100*avg((substr(ruling_ym_min,1,4) IN ('1940','1941','1942','1943','1944','1945','1946','1950','1952','1955'))::INT),1) pct_min_is_1940s_50s
FROM c GROUP BY 1 ORDER BY 2 DESC")
print(d, row.names = FALSE)
print(dbGetQuery(con, "SELECT ruling_ym_min, count(*) n FROM ruling_ein WHERE n_distinct_year >= 2 AND ruling_ym_first_seen <> ruling_ym_min GROUP BY 1 ORDER BY 2 DESC LIMIT 10"), row.names = FALSE)
dbDisconnect(con, shutdown = TRUE)
