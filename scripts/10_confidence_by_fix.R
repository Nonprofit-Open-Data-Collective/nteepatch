# Confidence by fix (kind x method) from the mission spot-check, weighted by volume.
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"
s <- read.csv(file.path(ROOT, "output/mission_review/reviewed_spotcheck.csv"))
s$m <- substr(s$res_method, 1, 2)
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"), read_only = TRUE)
v <- dbGetQuery(con, "SELECT kind, substr(res_method,1,2) m, count(*) n_orgs, sum(n_vintages) n_rows,
  count(*) FILTER (WHERE resolved = 'Z99') n_z99 FROM rc_cases GROUP BY ALL")
dbDisconnect(con, shutdown = TRUE)
a <- aggregate(cbind(yes = agree == "yes", close = agree == "close", no = agree == "no") ~ kind + m, s, sum)
a$n_chk <- a$yes + a$close + a$no
wil <- function(x, n, z = 1.96) { p <- x/n; c <- (p + z^2/(2*n)) / (1 + z^2/n); h <- z*sqrt(p*(1-p)/n + z^2/(4*n^2)) / (1 + z^2/n); cbind(c - h, c + h) }
a$pct_ok <- round(100 * (a$yes + a$close) / a$n_chk); ci <- wil(a$yes + a$close, a$n_chk)
a$ok_lo <- round(100 * ci[, 1]); a$pct_exact <- round(100 * a$yes / a$n_chk)
x <- merge(v, a, all.x = TRUE)
x$exp_wrong_orgs <- round(x$n_orgs * x$no / x$n_chk)
x$confidence <- with(x, ifelse(m == "un", "none",
  ifelse(is.na(n_chk), "unchecked",
  ifelse(ok_lo >= 80 & pct_exact >= 70, "high", ifelse(ok_lo >= 60, "medium", "low")))))
x <- x[order(-x$n_orgs), c("kind","m","n_orgs","n_rows","n_z99","n_chk","pct_exact","pct_ok","ok_lo","exp_wrong_orgs","confidence")]
write.csv(x, file.path(ROOT, "output/28_confidence_by_fix.csv"), row.names = FALSE)
print(x, row.names = FALSE)
