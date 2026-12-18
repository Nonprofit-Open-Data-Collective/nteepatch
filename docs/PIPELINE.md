# Pipeline: from source files to one NTEE code per EIN

This file is the map. Each stage lists its scripts in run order, what
they read, what they write, and whether the stage can be rerun without
human or LLM input. Everything runs from the repository root with
`Rscript` (R ≥ 4.3; packages: DBI, duckdb, arrow, data.table, digest,
knitr/quarto for the guide). `Rscript run_pipeline.R <stage>` runs one
stage; `Rscript run_pipeline.R all` runs the automatic stages A–F and H.

The method behind each decision is in
[analysis/guide/workflow_guide.qmd](https://nonprofit-open-data-collective.github.io/nteepatch/analysis/guide/workflow_guide.qmd).
The findings are in
[AUDIT_REPORT.md](https://nonprofit-open-data-collective.github.io/nteepatch/AUDIT_REPORT.md).
The LLM briefs are in
[inst/prompts/](https://nonprofit-open-data-collective.github.io/nteepatch/inst/prompts/).

    A sources ─► B database ─► C audit ─► D EIN profile ─► E routing ─► F crosswalks ─► G solution ─► H deliverables
     manifest     bmf_long      gaps,       rc_obs,          five          code + EIN       rules +        ntee_best,
     + hashes     efile tables  changes     adj_ein          scenarios     crosswalks       LLM waves      package data

## A. Sources: fetch and verify

| Script | Does | Writes |
|----|----|----|
| `scripts/00_source_manifest.R` | Lists every source file with URL, size, SHA-256 and update policy | `sources/source_manifest.csv`, `sources/source_manifest.sha256` |
| `scripts/01_fetch_sources.R check` | HEAD request for each file that can change, plus probes for new vintages | `sources/fetch_log/fetch_<date>_check.csv` |
| `scripts/01_fetch_sources.R download` | Downloads missing, new and changed files; hashes them; keeps superseded copies | `raw/<family>/…`, `sources/fetch_log/fetch_<date>_download.csv` |
| `scripts/00_parse_ntee_reference.R`, `00b_ntee_reference_union.R` | Parses the 2005 NTEE-CC list and unions the code lists | `reference/ntee_cc_2005.csv`, `reference/ntee_code_versions.csv` |

Source families and what a refresh means for each:

| Family | Files | Policy | On refresh |
|----|----|----|----|
| `raw_nccs_legacy`: NCCS legacy BMF extracts, 1989–2022 | 88 | **frozen** | Never re-downloaded. A changed hash is an error. |
| `nccs_processed_legacy`: NCCS processed legacy files | 86 | **frozen** | Same. |
| `raw_irs_monthly`: NCCS archive of the IRS monthly EO BMF (`raw/bmf/YYYY-MM-BMF.csv`) | 40 | append-only | New months are probed and added. Old months are not re-fetched. |
| `nccs_processed_current`: NCCS processed monthly BMF (`processed/bmf/YYYY_MM/…`) | 35 | append-only | Same. |
| `efile_v3_1`: e-file Part III mission and program tables, one file per tax year | 85 | append-only | New tax years are added. The latest year is re-checked, because it fills in as returns arrive. |
| `irs_current`: IRS `eo1.csv`–`eo4.csv` | 4 | **mutable** | Same URL, new content each month. Old copy kept as `<file>.<date>`. |
| `unified`: NCCS reconciled BMF (`unified/bmf/bmf_unified.csv`) | 1 | **mutable** | Same URL, possibly a different file. Compare hashes; rebuild if changed. |
| `unified_geocoded`, `ntee_resolved_crosswalk` | 2 | **mutable** | Same. |

The manifest hash (`sources/source_manifest.sha256`) fingerprints the
whole input set. Each data release quotes it, so a build can always be
tied to the exact files it used. The 2026-12 build used
`cedd9233…40cec`.

The check run on 2026-12-17 found two new NCCS processed monthly files
(2026-08 and 2026-09) and new content in IRS `eo1–4` and in the geocoded
unified file. These go into the next data vintage.

## B. Database build

| Script | Does | Writes (DuckDB tables in `bmf_ntee_audit.duckdb`) |
|----|----|----|
| `02_load_sources.R` | Loads every source file into its own table | `src.*`, `sources` |
| `02b_hashes.R` | Adds SHA-256 hashes and marks byte-identical monthly files as duplicates | `sources.sha256`, `sources.duplicate_of` |
| `03_build_long.R` | One row per (source file, EIN), with common fields and original NTEE values kept | `bmf_long` (399M rows), `bmf_long_mapping` |
| `15_ruling_year.R` | Ruling-date history; ruling year = earliest seen | `ruling_obs`, `ruling_ein` |
| `09_mission_review_sample.R` (first half) | Latest e-file mission per EIN | `efile_mission` |
| `24_efile_programs.R` | Latest Part III program descriptions (lines 4a–4c) with expense | `efile_programs` |

Automatic. Loading the 256 source files took about 1.5 hours; the
sources take 168 GB and the database 88 GB.

## C. Audit

| Script | Writes |
|----|----|
| `04_audit.R` | `output/01_…`–`18_…`: missing codes by vintage, gap filling, code changes per org, transitions, the legacy/IRS seam |
| `06_nteev2_edge_cases.R` | `output/26_…`, `output/nteev2_edge_case_rules.md`: NCCS vs fiscal NTEE-V2 conversions on 6,700 raw codes |

Automatic. The findings are written up in `AUDIT_REPORT.md`.

## D. EIN profile

| Script | Does | Writes |
|----|----|----|
| `07_reconcile_evidence.R` | Classifies every raw code observation (valid3, valid3mod, spec4, five, stub, …), resolves it to a field, and collects within-org evidence | `rc_obs` (195.6M rows), `rc_cases`, `rc_ein_evidence`, `ref_ntee_lookup` |
| `16_adjudicate_conflicts.R` | Per EIN: codes held, years per code, mode share, stable recent code, candidate list | `adj_ein`, `adj_years` |
| `12_reviewer_bundle.R` | One flat row per EIN with an ambiguous code, for review | `ein_bundle` |

Automatic.

## E. Routing by problem

| Script | Does | Writes |
|----|----|----|
| `19_ntee_best.R` | Applies the decision rules (G) and assigns each EIN a category 1–4 | `ntee_best` |
| `28_workflow_guide_tables.R` | Routes each EIN to one of five scenarios: consistent and valid; invalid with a reliable fix; invalid with an unreliable fix; inconsistent; none | `output/workflow_guide/*.csv` |
| `29_review_plan.R` | Assigns every EIN still needing judgment to a review wave (W1–W4; W4 = no usable text) | `output/review_plan/manifest.csv`, `plan_summary.csv` |

Automatic.

## F. Reusable crosswalks

| File | Rows | What it fixes | Built by |
|----|----|----|----|
| `reference/xwalk/ntee_code_xwalk.csv` | 22 | Raw code → code, for every org carrying it: typos (`052` → O52, `X26` → K26), chapter families (`N5XC` → N50, `P2C` → P40), undocumented IRS codes | `13_build_xwalks.R`, from mission review |
| `reference/xwalk/ntee_ein_xwalk.csv` | 107,023 | EIN (+ raw code) → code, for org-specific fixes: NTEEFINAL in other years, history, mission review, group siblings | `13_build_xwalks.R` |
| `reference/lookups/ntee_legacy_5char.csv` | — | NCCS’s 5-character legacy crosswalk (vendored) | NCCS |
| subsection preference (in `19_ntee_best.R`) | 10 | 501(c) type → preferred code among an org’s candidates (05 → J40, 06 → S41, 08 → Y41, …) | pilot, 94% acceptable |

Each row records its method, evidence, confidence and reviewer.
`scripts/nteev2_clean.R` reads both crosswalks, so any raw BMF column
can be converted with the same fixes.

## G. Solution: one decision per EIN

`19_ntee_best.R` makes the decision for every known EIN. The first rule
that applies wins:

1.  **Mission + programs review**
    (`output/adjudication/reviewed_cat2.csv`, waves W1–W3), or for orgs
    those waves could not code, the **Schedule O review** (W5) or the
    **name review** (W6), where one exists. `33_leftover_waves.R` builds
    the W5 and W6 inputs; `34_name_test.R` is the test that justified
    W6.
2.  **Earlier mission review** at high or medium confidence
    (`output/mission_review/reviewed_*.csv`).
3.  **History rules**:
    - a single code;
    - the subsection rule;
    - the hybrid rule (the mode if it holds ≥80% of years, else the
      latest code held 3+ years);
    - resolved invalid codes (crosswalks, NTEEFINAL, validated padding).
4.  Otherwise, **flagged** with no code.

**How it is run.** The rules are automatic and run for all EINs at once.
LLM review is **batched by problem, then by EIN**. Each wave is one
problem type with one brief, split into random 400-EIN batches. Each
wave is tested on one batch with a spot-check before it is launched (see
[inst/prompts/README.md](https://nonprofit-open-data-collective.github.io/nteepatch/inst/prompts/README.md)).

**What is needed.** The database (stages B–E), the briefs, and a
reviewer model. We used Claude Code subagents on Sonnet; any LLM API
with the same brief works. Reviewed files are merged by
`27_cat2_review_merge.R` (waves) or `21_cat3_merge.R` (category 3, first
round). Then `19_ntee_best.R` is rerun.

Validation scripts, rerun when the rules change: -
`10_confidence_by_fix.R`: confidence per invalid-code fix, from a
mission spot-check. - `17_score_rules_workflow.R`: conflict rules vs
blind mission review. - `18_mixed_valid_invalid.R`. -
`23_score_pilot.R`: the 2,000-org pilot. - `26_score_programs_test.R`:
mission vs mission + programs. - `30_score_calibration.R`: Haiku vs
Sonnet. - `14_test_nteev2_clean.R`: converter unit tests.

## H. Deliverables

| File | What |
|----|----|
| `output/ntee_best/ntee_best_<version>.parquet` | Full product: one row per EIN (3.75M): best code and label, NTEE-V2, org type, method, confidence, category, flag reason, conflict class, code history, candidates, first and last seen. |
| `output/ntee_best/ntee_best_compact_<version>.parquet` | The 10 columns most users need. |
| `output/ntee_best/ntee_best_counts*.csv` | Counts by category and method. |
| `reference/xwalk/*.csv` | The two crosswalks (F). |
| `R/`, `data/`, `man/`, `inst/`, `tests/`, `vignettes/` | The `nteepatch` R package, at the repository root: `ntee_best`, [`ntee_lookup()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_lookup.md), [`nteev2_clean()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteev2_clean.md), crosswalks, labeled review sets, rule scores, prompts. `data-raw/build_data.R` builds `data/` (stage H). |
| `docs/` | The pkgdown site, served by GitHub Pages. |
| `analysis/guide/workflow_guide.html` | Method documentation. |
| [DELIVERABLES.md](https://nonprofit-open-data-collective.github.io/nteepatch/DELIVERABLES.md) | What was delivered and how well the fixes work. |

## Versions

- **Data vintage** (`2026-12`): the month of the latest source file. It
  is set by the sources, not the code.
- **Build version** (`v4-2026-12-17`): one run of `19_ntee_best.R`. It
  is stored in every row’s `version` column and in the file name.
- **Package version** (`nteepatch` 0.2.0): semantic versioning for the
  code and its bundled data. A new data vintage is a minor bump (0.2.0).
  A rule change that alters codes is a minor bump. A bug-fix release
  with no data change bumps the last number (0.1.1).

`DESCRIPTION` carries `DataVintage`, `BuildVersion` and `SourceManifest`
fields.
[`nteepatch::nteepatch_version()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteepatch_version.md)
returns all three, so any result can be traced to its inputs.

## Building the package and site

The package lives at the repository root, next to `raw/` (168 GB of
downloads) and the 88 GB database, which are not in git. `R CMD build`,
[`devtools::check()`](https://devtools.r-lib.org/reference/check.html)
and
[`devtools::install()`](https://devtools.r-lib.org/reference/install.html)
copy the whole folder before they apply `.Rbuildignore`, so **never
build, check or install from the working folder**. Export the tracked
files and work there:

``` sh
git checkout-index -a --prefix=/tmp/nteepatch/   # tracked and staged files only
R CMD INSTALL /tmp/nteepatch
Rscript -e 'rcmdcheck::rcmdcheck("/tmp/nteepatch")'
Rscript -e 'pkgdown::build_site("/tmp/nteepatch", devel = TRUE)'   # then copy its docs/ back
```

[`roxygen2::roxygenise()`](https://roxygen2.r-lib.org/reference/roxygenize.html)
and
[`pkgload::load_all()`](https://pkgload.r-lib.org/reference/load_all.html)
are safe in place. A fresh clone from GitHub has no `raw/` folder or
database, so this applies only to the machine that runs the pipeline.

## Not in the pipeline

`scripts/explore/` holds exploratory and one-off check scripts that were
kept for the record. They are not needed to rebuild anything, and
`scripts/explore/01_download.sh` is superseded by `01_fetch_sources.R`.
