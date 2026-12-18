suppressPackageStartupMessages({ library(DBI); library(duckdb) })
con <- dbConnect(duckdb(), "D:/BMF_NTEE_AUDIT/bmf_ntee_audit.duckdb", read_only = TRUE)
rv <- unique(c(read.csv("D:/BMF_NTEE_AUDIT/output/mission_review/reviewed_spec4.csv")$ein2,
               read.csv("D:/BMF_NTEE_AUDIT/output/mission_review/reviewed_invalid.csv")$ein2))
duckdb_register(con, "rv", data.frame(ein2 = rv))
print(dbGetQuery(con, "
WITH c AS (
  SELECT ein2, kind, code,
    CASE WHEN res_method LIKE 'unresolved%' THEN 'unresolved'
         WHEN resolved = 'Z99' THEN 'Z99 (now unresolved)'
         ELSE 'resolved' END status
  FROM rc_cases),
e AS (  -- one row per org: worst status wins
  SELECT ein2, any_value(kind) kind, bool_or(code IN ('052','X26','N5XC','P2C','X2','W64','E66Z','O5','B2','P72')) code_rule,
         min(CASE status WHEN 'unresolved' THEN 1 WHEN 'Z99 (now unresolved)' THEN 2 ELSE 3 END) s
  FROM c GROUP BY ein2)
SELECT CASE s WHEN 1 THEN 'unresolved' WHEN 2 THEN 'Z99 -> unresolved' END status,
  CASE WHEN kind='spec4' THEN 'spec4 (x00 fallback)' WHEN code_rule THEN 'covered by code rule' ELSE kind END grp,
  count(*) orgs, count(m.ein2) with_mission,
  count(m.ein2) FILTER (WHERE e.ein2 NOT IN (SELECT ein2 FROM rv)) with_mission_not_yet_reviewed
FROM e LEFT JOIN efile_mission m USING (ein2) WHERE s < 3 GROUP BY ALL ORDER BY 1, 3 DESC"))
dbDisconnect(con, shutdown = TRUE)
