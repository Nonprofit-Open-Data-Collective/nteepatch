# nteev2_clean.R
# Convert raw NTEE codes (legacy NCCS NTEECC / NTEEFINAL, or IRS NTEE_CD) to NTEE-V2,
# recording how each code was resolved and how much to trust it.
#
#   source("nteev2_clean.R")
#   out <- nteev2_clean(ntee = bmf$NTEECC, source_type = "legacy_nteecc",
#                       companion = bmf$NTEEFINAL, ein = bmf$EIN)
#
# Output (one row per input):
#   ntee_orig              input exactly as given (odd forms carry meaning; never overwritten)
#   ntee_std               normalized: text before first comma, non-alphanumerics dropped, upper case
#   ntee_kind              valid3 | valid3mod | five | spec4 | undef3 | invalid3 | invalid4 | stub | nonalpha | missing | other
#   ntee_resolved          3-char field code used in the NTEE-V2 middle slot (x00 for common codes 01-19)
#   nteev2_org_type        AA MT PA RP MS MM NS RG  (from digits 2-3 of the raw code, or a reviewed type)
#   nteev2_subsector       ART EDU ENV HEL HMS IFA PSB REL MMB UNU UNI HOS
#   nteev2                 SUBSECTOR-CODE-TYPE, e.g. EDU-B70-MS ; NA when the input is missing
#   resolution_method      which rule produced ntee_resolved
#   resolution_confidence  high | medium | low | none
#
# Rules, in order (first one that applies wins):
#   valid code (incl. common codes -> x00) ; valid + 4th char -> drop 4th char ; 5-char NTEEFINAL ;
#   4-char specialty + same-row NTEEFINAL companion ; EIN crosswalk ; code crosswalk ;
#   4-char specialty padded (B117 -> B70) and validated, else x00 ; stub padded ; letter O read as zero ;
#   undefined common code -> x00 ; otherwise unresolved (UNU-Z99-RG).
# Decisions (2026-12-16 audit): UNI/HOS include specialty orgs (B1143 -> UNI-B43-MS; filter type RG
# to drop support orgs); NTEEFINAL beats padding; padding is validated against the NCCS lookup.

NTEEV2_DIR <- "D:/BMF_NTEE_AUDIT/reference"
NTEEV2_UNI <- c("B40", "B41", "B42", "B43", "B50")
NTEEV2_HOS <- c("E20", "E21", "E22", "E24")
NTEEV2_TYPES <- c("01" = "AA", "02" = "MT", "03" = "PA", "05" = "RP", "11" = "MS", "12" = "MM", "19" = "NS")
NTEEV2_AMBIGUOUS <- c("spec4", "undef3", "invalid3", "invalid4", "stub", "nonalpha", "five", "other")

nteev2_read_lookup <- function(path = file.path(NTEEV2_DIR, "lookups/ntee_code.csv")) {
  read.csv(path, colClasses = "character")$ntee_code
}
nteev2_read_5char <- function(path = file.path(NTEEV2_DIR, "lookups/ntee_legacy_5char.csv")) {
  d <- read.csv(path, colClasses = "character")
  setNames(sub("^[A-Z]{3}-([A-Z0-9]{3})-.*$", "\\1", d$NTEE2), d$NTEE)
}
nteev2_read_code_xwalk <- function(path = file.path(NTEEV2_DIR, "xwalk/ntee_code_xwalk.csv")) {
  if (!file.exists(path)) return(NULL)
  read.csv(path, colClasses = "character", na.strings = "")
}
nteev2_read_ein_xwalk <- function(path = file.path(NTEEV2_DIR, "xwalk/ntee_ein_xwalk.csv")) {
  if (!file.exists(path)) return(NULL)
  read.csv(path, colClasses = "character", na.strings = "")
}

ntee_standardize <- function(x) {
  x <- toupper(trimws(sub(",.*$", "", as.character(x))))
  x <- gsub("[^A-Z0-9]", "", x)
  x[x %in% c("", "UNDEFINED", "INVALID", "NA", "NAN", "NULL", "NONE", "0", "00", "000")] <- NA
  x
}

.d23 <- function(x) suppressWarnings(as.integer(substr(x, 2, 3)))
.is_spec <- function(x) { d <- .d23(x); !is.na(x) & grepl("^[A-Z][0-9]{2}", x) & !is.na(d) & d >= 1 & d <= 19 }
.type_from <- function(x) { t <- unname(NTEEV2_TYPES[substr(x, 2, 3)]); t[is.na(t)] <- "RG"; t }
.ein2 <- function(e) {
  d <- gsub("[^0-9]", "", as.character(e)); d <- ifelse(nchar(d) > 0 & nchar(d) <= 9, formatC(as.numeric(d), width = 9, flag = "0", format = "d"), NA)
  ifelse(is.na(d), NA, paste0("EIN-", substr(d, 1, 2), "-", substr(d, 3, 9)))
}

ntee_kind <- function(x, valid = nteev2_read_lookup()) {
  n <- nchar(x); a <- !is.na(x) & grepl("^[A-Z]", x); s <- .is_spec(x)
  k <- rep("other", length(x))
  k[is.na(x)] <- "missing"
  k[!is.na(x) & !grepl("^[A-Z]", x)] <- "nonalpha"
  k[a & n <= 2] <- "stub"
  k[a & n == 3 & x %in% valid] <- "valid3"
  k[a & n == 3 & !(x %in% valid) & s] <- "undef3"
  k[a & n == 3 & !(x %in% valid) & !s] <- "invalid3"
  k[a & n == 4 & s] <- "spec4"
  k[a & n == 4 & !s & substr(x, 1, 3) %in% valid] <- "valid3mod"
  k[a & n == 4 & !s & !(substr(x, 1, 3) %in% valid)] <- "invalid4"
  k[a & n == 5] <- "five"
  k
}

nteev2_subsector <- function(field) {
  f1 <- substr(field, 1, 1)
  out <- ifelse(f1 == "A", "ART", ifelse(f1 == "B", "EDU", ifelse(f1 %in% c("C", "D"), "ENV",
         ifelse(f1 %in% c("E", "F", "G", "H"), "HEL", ifelse(f1 %in% LETTERS[9:16], "HMS",
         ifelse(f1 == "Q", "IFA", ifelse(f1 %in% c("R", "S", "T", "U", "V", "W"), "PSB",
         ifelse(f1 == "X", "REL", ifelse(f1 == "Y", "MMB", "UNU")))))))))
  out[field %in% NTEEV2_UNI] <- "UNI"; out[field %in% NTEEV2_HOS] <- "HOS"
  out[is.na(field)] <- "UNU"
  out
}

nteev2_clean <- function(ntee, source_type = c("legacy_nteecc", "legacy_nteefinal", "irs"),
                         companion = NULL, ein = NULL,
                         code_xwalk = nteev2_read_code_xwalk(), ein_xwalk = nteev2_read_ein_xwalk(),
                         valid = nteev2_read_lookup(), legacy5 = nteev2_read_5char()) {
  source_type <- match.arg(source_type)
  if (source_type == "irs" && !is.null(companion)) warning("`companion` is ignored for IRS codes (the IRS file has no NTEEFINAL).")
  N <- length(ntee)
  x <- ntee_standardize(ntee); kind <- ntee_kind(x, valid)
  field <- rep(NA_character_, N); type <- .type_from(ifelse(is.na(x), "", x))
  method <- rep(NA_character_, N); conf <- rep(NA_character_, N)
  open <- rep(TRUE, N)
  put <- function(i, f, m, cf, t = NULL) {
    i <- which(i & open); if (!length(i)) return(invisible())
    f <- rep_len(f, N)[i]; field[i] <<- f; method[i] <<- rep_len(m, N)[i]; conf[i] <<- rep_len(cf, N)[i]
    if (!is.null(t)) { t <- rep_len(t, N)[i]; ok <- !is.na(t); type[i[ok]] <<- t[ok] }
    open[i] <<- FALSE
  }
  x00 <- function(v) paste0(substr(v, 1, 1), "00")
  as_field <- function(v) ifelse(.is_spec(v), x00(v), substr(v, 1, 3))   # common code -> x00
  five_field <- function(v) {                                            # 5-char NTEEFINAL -> field
    f <- ifelse(.is_spec(v), paste0(substr(v, 1, 1), substr(v, 4, 5)), substr(v, 1, 3))
    alt <- unname(legacy5[v])
    ifelse(f %in% valid & !.is_spec(f), f, ifelse(!is.na(alt), alt, ifelse(.is_spec(v), x00(v), NA)))
  }

  # 0. missing
  put(kind == "missing", NA, "missing", "none")
  # 1. valid 3-char (common codes 01-19 -> x00, type from digits 2-3)
  put(kind == "valid3", as_field(x), ifelse(.is_spec(x), "common code -> x00", "valid code"), "high")
  # 2. valid first 3 + extra 4th character (IRS B20Z, X200)
  put(kind == "valid3mod", as_field(x), "4th character dropped", "high")
  # 3. 5-char codes (legacy NTEEFINAL, e.g. I0360 -> I60 type PA)
  f5 <- ifelse(kind == "five", five_field(x), NA)
  put(kind == "five" & !is.na(f5), f5,
      ifelse(.is_spec(x), ifelse(f5 == x00(x), "5-char specialty -> x00", "5-char specialty field"), "5-char truncated"),
      ifelse(f5 == x00(x) & .is_spec(x), "medium", "high"))
  # 4. legacy 4-char specialty with same-row NTEEFINAL (B117 + B1170 -> B70)
  if (!is.null(companion) && source_type != "irs") {
    cx <- ntee_standardize(companion)
    use <- kind == "spec4" & !is.na(cx) & nchar(cx) == 5 & startsWith(cx, ifelse(is.na(x), "#", x))
    fc <- ifelse(use, five_field(cx), NA)
    put(use & !is.na(fc), fc, "companion NTEEFINAL", "high")
  }
  amb <- kind %in% NTEEV2_AMBIGUOUS
  # 5. EIN crosswalk (reviewed or history-based decisions for this organization)
  if (!is.null(ein) && !is.null(ein_xwalk) && nrow(ein_xwalk)) {
    e2 <- .ein2(ein)
    k1 <- match(paste(e2, x), paste(ein_xwalk$ein2, ein_xwalk$raw_code))
    k2 <- match(paste(e2, "*"), paste(ein_xwalk$ein2, ein_xwalk$raw_code))
    k <- ifelse(is.na(k1), k2, k1)
    hit <- amb & !is.na(k)
    xc <- ein_xwalk$ntee_code[k]
    put(hit, as_field(xc), paste0("ein crosswalk: ", ein_xwalk$method[k]), ein_xwalk$confidence[k],
        t = ifelse(.is_spec(xc), .type_from(xc), ein_xwalk$org_type[k]))
  }
  # 6. code crosswalk (raw code -> code; group-exemption families, typos, retired codes)
  if (!is.null(code_xwalk) && nrow(code_xwalk)) {
    k <- match(x, code_xwalk$raw_code)
    xc <- code_xwalk$ntee_code[k]
    put(amb & !is.na(k), as_field(xc), paste0("code crosswalk: ", code_xwalk$method[k]), code_xwalk$confidence[k],
        t = ifelse(.is_spec(xc), .type_from(xc), code_xwalk$org_type[k]))
  }
  # 7. 4-char specialty without NTEEFINAL: pad (B117 -> B70), validate, else x00
  pad <- paste0(substr(x, 1, 1), substr(x, 4, 4), "0")
  put(kind == "spec4" & pad %in% valid & !.is_spec(pad), pad, "specialty padded", "low")
  put(kind == "spec4", x00(x), "specialty -> x00 fallback", "low")
  # 8. stubs: 2-char pad with 0 (X2 -> X20), 1-char letter -> x00
  p2 <- paste0(x, "0")
  put(kind == "stub" & nchar(x) == 2 & p2 %in% valid & !.is_spec(p2), p2, "stub padded", "medium")
  put(kind == "stub" & nchar(x) == 1, paste0(x, "00"), "stub -> x00", "low")
  # 9. letter O keyed for zero (O5O -> O50, B3O -> B30)
  oz <- paste0(substr(x, 1, 1), gsub("O", "0", substr(x, 2, 3)))
  put(kind %in% c("invalid3", "invalid4") & grepl("O", substr(x, 2, 3)) & oz %in% valid, as_field(oz), "letter O read as zero", "medium")
  # 10. undefined common codes (B04, S10, legacy Z01-Z11 placeholders) -> x00 / Z99
  put(kind == "undef3", ifelse(substr(x, 1, 1) == "Z", "Z99", x00(x)), "undefined common code -> x00", "low", t = "RG")
  # 11. unresolved
  put(open, NA, "unresolved", "none", t = "RG")

  sub <- nteev2_subsector(field)
  data.frame(
    ntee_orig = as.character(ntee), ntee_std = x, ntee_kind = kind,
    ntee_resolved = field, nteev2_org_type = type, nteev2_subsector = sub,
    nteev2 = ifelse(kind == "missing", NA, paste(sub, ifelse(is.na(field), "Z99", field), type, sep = "-")),
    resolution_method = method, resolution_confidence = conf, stringsAsFactors = FALSE)
}
