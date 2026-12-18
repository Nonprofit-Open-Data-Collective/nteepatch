# NTEE -> NTEE-V2 conversion. Ported from scripts/nteev2_clean.R in the nteepatch pipeline;
# lookups and crosswalks come from the package's own data.

NTEEV2_UNI <- c("B40", "B41", "B42", "B43", "B50")
NTEEV2_HOS <- c("E20", "E21", "E22", "E24")
NTEEV2_TYPES <- c("01" = "AA", "02" = "MT", "03" = "PA", "05" = "RP", "11" = "MS", "12" = "MM", "19" = "NS")
NTEEV2_AMBIGUOUS <- c("spec4", "undef3", "invalid3", "invalid4", "stub", "nonalpha", "five", "other")
.legacy5 <- function(d = nteepatch::ntee_legacy_5char) {
  stats::setNames(sub("^[A-Z]{3}-([A-Z0-9]{3})-.*$", "\\1", d$nteev2), d$ntee_legacy)
}

#' Normalize raw NTEE codes
#'
#' Cuts text after the first comma, drops other non-alphanumeric characters and upper-cases.
#' Placeholder strings (`INVALID`, `UNDEFINED`, `NA`, `0`, `000`, ...) become `NA`.
#' @param x Character vector of raw codes.
#' @return Character vector.
#' @examples
#' ntee_standardize(c(" b43 ", "E01,", "INVALID"))
#' @export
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

#' Classify the form of a (standardized) NTEE code
#'
#' One of `valid3`, `valid3mod` (valid code + a 4th character), `five` (5-character legacy
#' NTEEFINAL), `spec4` (4-character specialty code), `undef3`, `invalid3`, `invalid4`, `stub`,
#' `nonalpha`, `missing` or `other`.
#' @param x Character vector, output of [ntee_standardize()].
#' @param valid Valid 3-character codes. Defaults to [ntee_codes].
#' @return Character vector.
#' @examples
#' ntee_kind(ntee_standardize(c("B20", "B20Z", "B117", "I0360", "X2", "052")))
#' @export
ntee_kind <- function(x, valid = nteepatch::ntee_codes$ntee_code) {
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

#' NTEE-V2 subsector of a 3-character field code
#'
#' From the first letter, with `UNI` for B40-B43 and B50 and `HOS` for E20-E22 and E24.
#' @param field Character vector of 3-character field codes.
#' @return Character vector of subsector codes.
#' @examples
#' nteev2_subsector(c("B43", "B82", "E22", "X20"))
#' @export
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

#' Convert raw NTEE codes to NTEE-V2, with a resolution method and confidence
#'
#' Works row by row on any raw NTEE column: legacy NCCS `NTEECC` (optionally with the same-row
#' `NTEEFINAL` as `companion`), legacy `NTEEFINAL` itself, or IRS `NTEE_CD`. Rules apply in a
#' fixed order and the first that applies wins: valid code; valid code + 4th character; 5-character
#' code; specialty code with companion `NTEEFINAL`; EIN crosswalk; code crosswalk; specialty code
#' padded and validated, else x00; stub padded; letter O read as zero; undefined common code -> x00;
#' otherwise unresolved (`UNU-Z99-RG`). Missing input gives `NA`, not `UNU-Z99-RG`.
#'
#' The source matters: a companion `NTEEFINAL` is used only for legacy input (IRS files have
#' none, so IRS specialty codes can only be padded or resolved through the EIN crosswalk).
#' See `vignette("nteepatch")` and the workflow guide for how this differs from NCCS's
#' `transform_ntee_code()` and fiscal's `get_nteev2()`.
#'
#' This converts one observation at a time. For the best code per organization across all
#' years, use [ntee_lookup()] / [ntee_best].
#' @param ntee Character vector of raw codes.
#' @param source_type `"legacy_nteecc"`, `"legacy_nteefinal"` or `"irs"`.
#' @param companion Optional same-row legacy `NTEEFINAL` (legacy input only).
#' @param ein Optional EINs, to apply the EIN crosswalk.
#' @param code_xwalk,ein_xwalk Crosswalks; default to the packaged [ntee_code_xwalk] and
#'   [ntee_ein_xwalk]. Pass `NULL` to skip one.
#' @param valid,legacy5 Lookups; default to packaged data.
#' @return A data frame with one row per input: `ntee_orig`, `ntee_std`, `ntee_kind`,
#'   `ntee_resolved`, `nteev2_org_type`, `nteev2_subsector`, `nteev2`, `resolution_method`,
#'   `resolution_confidence`.
#' @examples
#' nteev2_clean(c("B20", "B11", "B20Z", "B117", "052", "X2", ""), "irs")
#' nteev2_clean("S034", "legacy_nteecc", companion = "S0341")
#' @export
nteev2_clean <- function(ntee, source_type = c("legacy_nteecc", "legacy_nteefinal", "irs"),
                         companion = NULL, ein = NULL,
                         code_xwalk = nteepatch::ntee_code_xwalk, ein_xwalk = nteepatch::ntee_ein_xwalk,
                         valid = nteepatch::ntee_codes$ntee_code, legacy5 = .legacy5()) {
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
