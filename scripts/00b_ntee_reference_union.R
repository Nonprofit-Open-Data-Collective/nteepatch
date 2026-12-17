# Union of NTEE code lists -> reference/ntee_code_versions.csv
suppressPackageStartupMessages(library(data.table))
R <- "D:/BMF_NTEE_AUDIT/reference/"
a <- fread(paste0(R, "mission-taxonomies/all-ntee-original.csv"), colClasses = "character", select = 1:2)[nchar(ntee) == 3]
b <- fread(paste0(R, "mission-taxonomies/ntee.csv"), colClasses = "character", select = 1:2)[nchar(ntee) == 3]
c <- fread(paste0(R, "ntee_cc_2005.csv"), colClasses = "character")[level != "major"]
d <- fread(paste0(R, "lookups/ntee_code.csv"), colClasses = "character")
u <- data.table(ntee3 = sort(unique(c(a$ntee, b$ntee, c$ntee3, d$ntee_code))))
u[, `:=`(in_ntee_original = ntee3 %in% a$ntee, in_nodc_ntee = ntee3 %in% b$ntee,
         in_ntee_cc_2005 = ntee3 %in% c$ntee3, in_nccs_lookup_2025 = ntee3 %in% d$ntee_code)]
u <- merge(u, d[, .(ntee3 = ntee_code, definition = ntee_code_definition)], all.x = TRUE)
u[is.na(definition), definition := c$description[match(ntee3, c$ntee3)]]
u[is.na(definition), definition := a$description[match(ntee3, a$ntee)]]
fwrite(u, paste0(R, "ntee_code_versions.csv"))
print(u[, .N, by = .(in_ntee_original, in_ntee_cc_2005, in_nccs_lookup_2025)][order(-N)])
cat("\nIn some list but NOT the NCCS 2025 lookup:\n"); print(u[!in_nccs_lookup_2025, .(ntee3, in_ntee_original, in_ntee_cc_2005, definition)])
