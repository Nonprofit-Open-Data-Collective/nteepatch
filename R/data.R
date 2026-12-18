#' Best NTEE code per EIN
#'
#' One row per EIN ever seen in an IRS or NCCS Business Master File, 1989 to the data vintage
#' (about 3.75 million). Each organization gets one decision: its best 3-character NTEE code,
#' the NTEE-V2 code built from it, how the code was chosen and how much to trust it.
#'
#' Codes are chosen from the organization's full code history. Invalid codes are resolved with
#' crosswalks, legacy NTEEFINAL and validated padding. Conflicting codes are settled by the
#' subsection rule, the hybrid rule, or LLM review of the e-filed mission and Form 990 program
#' text. See [ntee_patch_rules] for the evidence behind each method's confidence.
#'
#' @format A data frame:
#' \describe{
#'   \item{ein}{EIN as a 9-digit integer; see [ein_int()] and [ein_format()].}
#'   \item{best_ntee}{Best 3-character NTEE code (`NA` when none can be assigned).}
#'   \item{nteev2}{NTEE-V2 code, `SUBSECTOR-CODE-TYPE`, assembled directly from `best_ntee` and `org_type`.}
#'   \item{org_type}{RG (regular) or a specialty type: AA, MT, PA, RP, MS, MM, NS.}
#'   \item{confidence}{high, medium, low or none. Most high codes are consistent across sources, not reviewed against mission text.}
#'   \item{category}{1 = automatic, high confidence; 2 = automatic but flagged (medium/low);
#'     3 = has a mission but it is too vague to code; 4 = no usable code and no text.}
#'   \item{method}{How the code was chosen (e.g. `single code in history`, `subsection rule: ...`,
#'     `hybrid rule: ...`, `mission + programs review`).}
#' }
#' The build version is in `attr(ntee_best, "build_version")`.
#' @source Pipeline in <https://github.com/Nonprofit-Open-Data-Collective/nteepatch>; see [nteepatch_version()].
"ntee_best"

#' Counts of EINs by category, method and confidence in [ntee_best]
#' @format A data frame: `category`, `method_group`, `confidence`, `n_eins`, `pct`.
"ntee_best_counts"

#' Evidence behind each fix rule's confidence
#'
#' One row per decision rule: what it applies to, the confidence it assigns, and the
#' validation that supports it (how many cases were checked against mission or program text,
#' and the share judged acceptable).
#' @format A data frame: `rule`, `applies_to`, `confidence`, `evidence`, `n_checked`,
#'   `pct_acceptable`, `source` (file in the pipeline repository).
"ntee_patch_rules"

#' Labeled review sets ("ground truth")
#'
#' Organizations whose NTEE code was judged from their own mission statement (and, for some,
#' Form 990 program descriptions) by a reviewer that did not see the rule-based answer.
#' Use them to score a coding rule or model.
#'
#' * `conflict pilot 2026-12`: 2,000 orgs whose history holds valid codes from different major groups.
#'   For 800 of them, a second review used program text as well, and an arbiter settled disagreements.
#' * `invalid-code fix spot-check 2026-12`: 367 orgs whose raw code was invalid. Each records whether
#'   the automatic fix was acceptable.
#'
#' Labels come from LLM review (Claude Sonnet subagents) with arbiter adjudication, not from
#' human coders. Treat them as a strong reference rather than certainty: spot-checks of the same
#' process found 90 to 100 percent of answers acceptable.
#' @format A data frame:
#' \describe{
#'   \item{label_set, task}{Which review and what was asked.}
#'   \item{ein2, org_name, subsection}{The organization.}
#'   \item{candidates}{Codes in its history (conflict pilot).}
#'   \item{rule, rule_code}{The rule being tested and its answer.}
#'   \item{label_code, label_type, label_confidence}{The adjudicated answer.}
#'   \item{label_input}{`mission` or `mission + programs`.}
#'   \item{acceptable_codes}{All codes the reviewer judged defensible, `;`-separated.}
#'   \item{adjudication}{`one review`, `two reviews agreed`, `two reviews + arbiter`.}
#'   \item{rule_acceptable}{Was the rule's answer acceptable?}
#'   \item{labeler, notes}{Who labeled it, and the reviewer's note.}
#' }
"ntee_labels"

#' Code-level crosswalk: raw code to NTEE code
#'
#' Fixes that apply to every organization carrying a raw code: typos (`052` -> O52, `X26` -> K26),
#' chapter families (`N5XC` -> N50, `P2C` -> P40) and undocumented IRS codes. Each row is backed by
#' mission review of the organizations carrying the code.
#' @format A data frame: `raw_code`, `ntee_code`, `org_type`, `method`, `evidence`, `confidence`,
#'   `reviewed_by`, `review_date`.
"ntee_code_xwalk"

#' EIN-level crosswalk: organization (and raw code) to NTEE code
#'
#' Organization-specific resolutions of ambiguous codes: NTEEFINAL from another year, the org's
#' history, group siblings, or mission review. `raw_code = "*"` applies to any ambiguous code of
#' that EIN. Used by [nteev2_clean()] when `ein` is given.
#' @format A data frame: `ein2`, `raw_code`, `ntee_code`, `org_type`, `method`, `evidence`,
#'   `confidence`, `reviewed_by`, `review_date`, `bundle_version`.
"ntee_ein_xwalk"

#' Subsection preference rule
#'
#' For a non-501(c)(3) organization with conflicting codes, the candidate implied by its 501(c)
#' subsection is chosen (lowest `rank` first; `code_prefix` matches a code or its start). In the
#' 2,000-org pilot the rule's pick was acceptable in 94 percent of the 308 cases where it fired.
#' @format A data frame: `subsection`, `rank`, `code_prefix`, `confidence`.
"ntee_subsection_rule"

#' Valid NTEE codes (NCCS lookup)
#' @format A data frame: `ntee_code`, `definition`, `description`, `naics_code`, `effective_date`.
#' @source NCCS lookups, <https://nccsdata.s3.us-east-1.amazonaws.com/lookups/bmf/latest/>.
"ntee_codes"

#' NTEE-V2 subsectors
#' @format A data frame: `subsector`, `definition`.
"nteev2_subsectors"

#' NCCS legacy 5-character crosswalk (vendored)
#' @format A data frame: `ntee_legacy`, `nteev2`.
"ntee_legacy_5char"
