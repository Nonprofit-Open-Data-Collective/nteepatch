# 22_cat2_pilot_input.R: 2,000-org pilot of category 2 cross-major conflicts with a mission.
# Strata: confidence medium / low x 1,000 each (deterministic hash order); excludes the earlier
# 300-org adjudication sample. Blind input: candidates shuffled with definitions, no years,
# counts or rule picks. Writes output/adjudication/pilot2k/batch_NN.csv (4 x 500) and table pilot2k.
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output/adjudication/pilot2k")
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
q <- function(s) dbGetQuery(con, s)
smp <- q("
WITH c AS (
  SELECT b.ein2, b.confidence stratum, b.best_ntee hybrid, b.org_type, a.r_mode, a.r_recent, a.r_stable_recent, a.r_mode_last10,
    a.r_longest_run, a.mode_share, a.n_rule_answers, a.candidates, a.seq, m.mission,
    row_number() OVER (PARTITION BY b.confidence ORDER BY hash(b.ein2 || 'pilot2k')) rk
  FROM ntee_best b JOIN adj_ein a USING (ein2) JOIN efile_mission m USING (ein2)
  WHERE b.category LIKE '2%' AND b.method LIKE 'hybrid%' AND a.conflict_class = 'conflict: different majors'
    AND b.ein2 NOT IN (SELECT ein2 FROM adj_sample))
SELECT c.* EXCLUDE (rk), n.org_name, n.subsection FROM c
LEFT JOIN (SELECT l.ein2, arg_max(l.org_name, l.vintage_ym) org_name, arg_max(l.subsection, l.vintage_ym) subsection
           FROM bmf_long l WHERE l.ein2 IN (SELECT ein2 FROM c WHERE rk <= 1000) GROUP BY l.ein2) n USING (ein2)
WHERE rk <= 1000 ORDER BY hash(ein2 || 'order')")
dbWriteTable(con, "pilot2k", smp, overwrite = TRUE)
dbDisconnect(con, shutdown = TRUE)
defs <- read.csv(file.path(ROOT, "reference/lookups/ntee_code.csv"), colClasses = "character")
d <- setNames(defs$ntee_code_definition, defs$ntee_code)
set.seed(20261217)
smp$candidate_list <- vapply(strsplit(smp$candidates, ";"), function(v) {
  v <- sample(v); paste(sprintf("%s {%s}", v, ifelse(is.na(d[v]), "major group, field unspecified", d[v])), collapse = " ;; ") }, "")
smp$mission <- substr(gsub("\\s+", " ", smp$mission), 1, 600)
blind <- smp[, c("ein2", "org_name", "subsection", "mission", "candidate_list")]
blind$batch <- sprintf("%02d", rep(1:4, length.out = nrow(blind)))
for (b in unique(blind$batch)) write.csv(blind[blind$batch == b, names(blind) != "batch"], file.path(OUT, paste0("batch_", b, ".csv")), row.names = FALSE, na = "")
cat(nrow(smp), "orgs\n"); print(table(smp$stratum)); print(table(lengths(strsplit(smp$candidates, ";"))))
