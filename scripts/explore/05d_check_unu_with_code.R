d <- read.csv("D:/BMF_NTEE_AUDIT/output/24_nteev2_fiscal_vs_nccs.csv", colClasses = "character"); d$n <- as.numeric(d$n)
x <- d[grepl("^UNU-", d$nccs_nteev2) & !grepl("^UNU-Z99-", d$nccs_nteev2), ]
cat("rows with UNU subsector but a real code:\n"); print(aggregate(n ~ source, x, sum))
print(head(x[order(-x$n), c("source","ntee_code_raw","nccs_nteev2","fiscal_nteev2","n")], 12), row.names = FALSE)
