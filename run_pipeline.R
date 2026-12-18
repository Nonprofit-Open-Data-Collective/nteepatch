# run_pipeline.R: run one stage of the pipeline, or all automatic stages, in order.
#   Rscript run_pipeline.R A        # sources: manifest + check for new or changed files
#   Rscript run_pipeline.R all      # A-F and H (G's LLM review waves are run separately; see inst/prompts/README.md)
# Stages and scripts are documented in PIPELINE.md.
STAGES <- list(
  A = c("00_source_manifest.R", "01_fetch_sources.R check", "00_parse_ntee_reference.R", "00b_ntee_reference_union.R"),
  B = c("02_load_sources.R", "02b_hashes.R", "03_build_long.R", "15_ruling_year.R", "09_mission_review_sample.R", "24_efile_programs.R"),
  C = c("04_audit.R", "06_nteev2_edge_cases.R"),
  D = c("07_reconcile_evidence.R", "16_adjudicate_conflicts.R", "12_reviewer_bundle.R"),
  F = c("13_build_xwalks.R", "14_test_nteev2_clean.R"),
  E = c("21_cat3_merge.R", "27_cat2_review_merge.R", "19_ntee_best.R", "28_workflow_guide_tables.R", "29_review_plan.R"),
  V = c("10_confidence_by_fix.R", "17_score_rules_workflow.R", "18_mixed_valid_invalid.R", "23_score_pilot.R",
        "26_score_programs_test.R", "30_score_calibration.R", "31_score_best_vs_alt.R", "34_name_test.R score"),
  H = c("../data-raw/build_data.R", "32_deliverables_report.R"))
ORDER <- c("A", "B", "C", "D", "F", "E", "V", "H")
arg <- if (length(commandArgs(TRUE))) toupper(commandArgs(TRUE)[1]) else stop("give a stage: ", paste(ORDER, collapse = " "), " or all")
run <- if (arg == "ALL") ORDER else arg
stopifnot(all(run %in% ORDER))
RS <- file.path(R.home("bin"), "Rscript")
for (st in run) for (s in STAGES[[st]]) {
  p <- strsplit(s, " ")[[1]]; f <- file.path("scripts", p[1])
  cat(format(Sys.time(), "%H:%M:%S"), "stage", st, ":", s, "\n")
  rc <- system2(RS, c(shQuote(f), p[-1]))
  if (rc != 0) stop("failed: ", s)
}
