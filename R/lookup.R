#' Normalize EINs to the 9-digit integer used in [ntee_best]
#'
#' Accepts `"EIN-12-3456789"`, `"12-3456789"`, `"123456789"` or numbers; leading zeros may be missing.
#' @param ein Vector of EINs.
#' @return Integer vector (`NA` where the input has no digits or more than 9).
#' @examples
#' ein_int(c("EIN-01-0274898", "01-0274898", "10274898", 10274898))
#' @export
ein_int <- function(ein) {
  d <- gsub("[^0-9]", "", as.character(ein))
  d[nchar(d) == 0 | nchar(d) > 9] <- NA
  as.integer(d)
}

#' Format integer EINs as `EIN-XX-XXXXXXX` (the pipeline's `ein2`)
#' @param ein Vector of EINs in any form accepted by [ein_int()].
#' @return Character vector.
#' @examples
#' ein_format(10274898)
#' @export
ein_format <- function(ein) {
  i <- ein_int(ein); s <- formatC(i, width = 9, flag = "0", format = "d")
  ifelse(is.na(i), NA_character_, paste0("EIN-", substr(s, 1, 2), "-", substr(s, 3, 9)))
}

#' Look up the best NTEE code for organizations
#'
#' Returns one row per input EIN (in input order) from [ntee_best]: the chosen 3-character code,
#' NTEE-V2, org type, how it was decided, its confidence and its category. EINs never seen in
#' any BMF file return `NA`s.
#' @param ein Vector of EINs in any form accepted by [ein_int()].
#' @param min_confidence Optional: codes below this confidence (`"high"`, `"medium"`, `"low"`)
#'   are returned as `NA`, with the method and confidence kept, so you can see what was withheld.
#' @return A data frame with `ein`, `ein2`, `best_ntee`, `nteev2`, `org_type`, `confidence`,
#'   `category`, `method`.
#' @examples
#' ntee_lookup(c("EIN-01-0274898", "01-0508136", "000000000"))
#' ntee_lookup("01-0274898", min_confidence = "high")
#' @export
ntee_lookup <- function(ein, min_confidence = NULL) {
  b <- nteepatch::ntee_best
  e <- ein_int(ein); k <- match(e, b$ein)
  out <- data.frame(ein = e, ein2 = ein_format(e),
    best_ntee = as.character(b$best_ntee[k]), nteev2 = as.character(b$nteev2[k]),
    org_type = as.character(b$org_type[k]), confidence = as.character(b$confidence[k]),
    category = b$category[k], method = as.character(b$method[k]), stringsAsFactors = FALSE)
  if (!is.null(min_confidence)) {
    lv <- c("high", "medium", "low", "none"); min_confidence <- match.arg(min_confidence, lv[1:3])
    drop <- !is.na(out$confidence) & match(out$confidence, lv) > match(min_confidence, lv)
    out$best_ntee[drop] <- NA; out$nteev2[drop] <- NA
  }
  out
}

#' Data vintage, build and package version
#'
#' Ties results to their inputs. `data_vintage` is the month of the latest source file;
#' `build_version` is the run of the pipeline that produced [ntee_best]; `source_manifest` is
#' the SHA-256 of the source manifest (every input file and its hash, see the repository's
#' `sources/source_manifest.csv`).
#' @return A named list.
#' @examples
#' nteepatch_version()
#' @export
nteepatch_version <- function() {
  d <- utils::packageDescription("nteepatch")
  list(package = d$Version, data_vintage = d$DataVintage, build_version = d$BuildVersion,
       build_version_data = attr(nteepatch::ntee_best, "build_version"), source_manifest = d$SourceManifest)
}

#' Path to an LLM adjudication brief shipped with the package
#'
#' The briefs used to code organizations from mission and program text. See `README.md` in the
#' same folder for how batches are built, run and merged.
#' @param name One of `"README"`, `"A_uncoded_mission_only"`, `"B_conflict_mission_only"`,
#'   `"C_conflict_mission_programs"`, `"D_uncoded_mission_programs"`, `"E_arbiter"`,
#'   `"F_spot_check"`, `"G_schedule_o"`, `"H_name_only"`. With no argument, lists them.
#' @return A file path, or the available names.
#' @examples
#' nteepatch_prompt()
#' readLines(nteepatch_prompt("C_conflict_mission_programs"), n = 5)
#' @export
nteepatch_prompt <- function(name = NULL) {
  d <- system.file("prompts", package = "nteepatch")
  if (is.null(name)) return(sub("\\.md$", "", list.files(d, pattern = "\\.md$")))
  f <- file.path(d, paste0(name, ".md")); if (!file.exists(f)) stop("no prompt named ", name)
  f
}
