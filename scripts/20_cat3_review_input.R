# 20_cat3_review_input.R: export category 3 orgs (mission available, no usable NTEE code) in
# batches for mission review. Reviews come back as cat3_v1/reviewed_batch_NN.csv.
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output/mission_review/cat3_v1")
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"), read_only = TRUE)
d <- dbGetQuery(con, "
  WITH c3 AS (SELECT ein2 FROM ntee_best WHERE category LIKE '3%'),
  lat AS (SELECT l.ein2, arg_max(l.org_name, l.vintage_ym) bmf_name, arg_max(l.subsection, l.vintage_ym) subsection,
                 arg_max(l.state, l.vintage_ym) state, arg_max(l.activity_codes, l.vintage_ym) activity_codes
          FROM bmf_long l JOIN c3 USING (ein2) GROUP BY l.ein2),
  raw AS (SELECT ein2, string_agg(DISTINCT code, ' ') raw_codes FROM rc_obs WHERE code IS NOT NULL GROUP BY ein2)
  SELECT b.ein2, coalesce(n.bmf_name, m.efile_name) org_name, n.subsection, n.state, n.activity_codes, r.raw_codes,
         regexp_replace(m.mission, '\\s+', ' ', 'g') mission
  FROM ntee_best b JOIN efile_mission m USING (ein2) LEFT JOIN lat n USING (ein2) LEFT JOIN raw r USING (ein2)
  WHERE b.category LIKE '3%' ORDER BY b.ein2")
dbDisconnect(con, shutdown = TRUE)
d$mission <- substr(d$mission, 1, 600)
k <- 9; d$batch <- sprintf("%02d", rep(seq_len(k), length.out = nrow(d)))
for (b in unique(d$batch)) write.csv(d[d$batch == b, names(d) != "batch"], file.path(OUT, paste0("batch_", b, ".csv")), row.names = FALSE)
cat(nrow(d), "rows in", k, "batches\n"); print(table(d$subsection))
