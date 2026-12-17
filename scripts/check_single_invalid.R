suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb(), "D:/BMF_NTEE_AUDIT/bmf_ntee_audit.duckdb", read_only = TRUE)
print(dbGetQuery(con, "
WITH e AS (
  SELECT ein2,
    count(DISTINCT code) n_codes,
    count(DISTINCT code) FILTER (WHERE kind IN ('valid3','valid3mod','five')) n_valid,
    count(DISTINCT code) FILTER (WHERE kind NOT IN ('valid3','valid3mod','five','missing')) n_ambig,
    bool_or(code IS NOT NULL) any_code, any_value(kind) FILTER (WHERE kind NOT IN ('valid3','valid3mod','five','missing')) kind1
  FROM rc_obs GROUP BY ein2)
SELECT CASE WHEN NOT any_code THEN 'never coded'
            WHEN n_valid = 0 AND n_codes = 1 THEN 'single code, invalid/ambiguous'
            WHEN n_valid = 0 THEN 'several codes, all invalid/ambiguous'
            WHEN n_ambig > 0 THEN 'valid + invalid/ambiguous codes'
            ELSE 'valid codes only' END situation,
  count(*) n_eins
FROM e GROUP BY 1 ORDER BY 2 DESC"))
print(dbGetQuery(con, "
WITH e AS (SELECT ein2, count(DISTINCT code) n_codes, count(DISTINCT code) FILTER (WHERE kind IN ('valid3','valid3mod','five')) n_valid,
                  any_value(kind) FILTER (WHERE code IS NOT NULL) kind1, any_value(src) FILTER (WHERE code IS NOT NULL) src1
           FROM rc_obs GROUP BY ein2)
SELECT kind1 kind, src1, count(*) n_eins FROM e WHERE n_valid = 0 AND n_codes = 1 GROUP BY ALL ORDER BY 3 DESC"))
dbDisconnect(con, shutdown = TRUE)
