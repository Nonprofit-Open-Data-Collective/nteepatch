# Parse reference/ntee-two-page-2005.raw.txt (pdftotext of ntee-two-page-2005.pdf,
# NCCS NTEE-CC list rev. May 2005) into reference/ntee_cc_2005.csv
x <- paste(readLines("D:/BMF_NTEE_AUDIT/reference/ntee-two-page-2005.raw.txt", warn = FALSE), collapse = " ")
x <- iconv(x, "UTF-8", "UTF-8", sub = "")
x <- gsub("\u2019", "'", iconv(x, "UTF-8", "UTF-8", sub = ""))
x <- sub("NEC = Not Elsewhere Classified.*$", "", x)                 # drop footer
pos <- gregexpr("\\b[A-Z][0-9][0-9A-Z]\\b", x)[[1]]
codes <- regmatches(x, list(pos))[[1]]
ends <- c(pos[-1] - 1, nchar(x))
desc <- trimws(substring(x, pos + 3, ends))
desc <- trimws(sub("\\s[A-Z]\\s[A-Z][A-Z ,&'\\-]+$", "", desc))     # strip trailing major-group header
desc <- gsub("\\s+", " ", desc)
majors <- regmatches(x, gregexpr("(^|\\s)[A-Z]\\s[A-Z][A-Z ,&'\\-]{3,}?(?=\\s[A-Z][0-9]{2}\\s)", x, perl = TRUE))[[1]]
majors <- trimws(majors)
maj <- data.frame(ntee3 = substr(majors, 1, 1), major = substr(majors, 1, 1), description = trimws(substring(majors, 3)), level = "major")
cc  <- data.frame(ntee3 = codes, major = substr(codes, 1, 1), description = desc,
                  level = ifelse(substr(codes, 2, 3) %in% sprintf("%02d", 1:19), "common_code", "core"))
out <- rbind(maj, cc[!duplicated(cc$ntee3), ])
write.csv(out, "D:/BMF_NTEE_AUDIT/reference/ntee_cc_2005.csv", row.names = FALSE)
cat(nrow(maj), "major groups;", sum(out$level != "major"), "codes\n")
print(table(out$major[out$level != "major"]))
print(out[out$ntee3 %in% c("A", "A6B", "G9B", "N6A", "P88", "Y44", "Z99", "B43", "T22"), ], row.names = FALSE)
