# 25_programs_test_input.R: does adding Part III program service accomplishments improve mission review?
# Sample: 800 pilot2k orgs with program text (400 medium, 400 low; hash order).
# Arm B: name + subsection + mission + programs. Arm C: name + subsection + mission (rerun of the pilot
# condition, to measure run-to-run noise). Same candidate lists (same shuffle) as the pilot; row order
# reshuffled per arm. Writes output/adjudication/programs_test/{progs,mission}_batch_NN.csv and table progtest.
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output/adjudication/programs_test")
dir.create(OUT, showWarnings = FALSE, recursive = TRUE)
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
smp <- dbGetQuery(con, "
WITH c AS (
  SELECT k.ein2, k.stratum, m.mission_src, p.prog_year, m.mission_year, p.programs, p.n_prog,
    row_number() OVER (PARTITION BY k.stratum ORDER BY hash(k.ein2 || 'progtest')) rk
  FROM pilot2k k JOIN efile_mission m USING (ein2) JOIN efile_programs p USING (ein2))
SELECT * EXCLUDE (rk) FROM c WHERE rk <= 400")
dbWriteTable(con, "progtest", smp, overwrite = TRUE)
dbDisconnect(con, shutdown = TRUE)
pil <- do.call(rbind, lapply(sprintf("%s/output/adjudication/pilot2k/batch_%02d.csv", ROOT, 1:4), read.csv, colClasses = "character"))
x <- merge(pil, smp[, c("ein2", "programs")], by = "ein2")
x$programs <- substr(x$programs, 1, 900)
cols_c <- c("ein2", "org_name", "subsection", "mission", "candidate_list")
set.seed(1); xb <- x[sample(nrow(x)), c(cols_c[1:4], "programs", "candidate_list")]
set.seed(2); xc <- x[sample(nrow(x)), cols_c]
for (i in 1:2) {
  r <- ((i - 1) * 400 + 1):(i * 400)
  write.csv(xb[r, ], sprintf("%s/progs_batch_%02d.csv", OUT, i), row.names = FALSE, na = "")
  write.csv(xc[r, ], sprintf("%s/mission_batch_%02d.csv", OUT, i), row.names = FALSE, na = "")
}
cat(nrow(x), "orgs\n"); print(table(smp$stratum)); print(table(smp$mission_src))
