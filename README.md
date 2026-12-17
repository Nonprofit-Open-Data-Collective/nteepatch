# ntee_fix

A proposed workflow for fixing invalid, conflicting and missing NTEE codes in the IRS Business Master File (BMF). It is built on an audit of every BMF archive NCCS publishes, 1989–2026.

The full findings are in [AUDIT_REPORT.md](AUDIT_REPORT.md). In short:

- **Missing codes are a new gap.** Legacy NCCS BMF files have a code for nearly every organization. The raw IRS BMF (2023 onward) is 30–33% missing.
- **History fills most of it.** 90.6% of orgs missing a code today have one in a legacy NCCS file.
- **About 93% of EINs can be coded automatically,** from a single valid code, a hybrid rule for conflicting codes, or crosswalks. About 1.7% are candidates for adjudication against their mission statements. About 2.9% have no usable code and no mission.

## What's here

| Path | Contents |
|---|---|
| `AUDIT_REPORT.md` | Findings, workflow counts, conflict-rule test |
| `scripts/nteev2_clean.R` | **The converter**: raw NTEE (legacy NTEECC, NTEEFINAL or IRS NTEE_CD) to NTEE-V2, with resolution method and confidence |
| `reference/xwalk/ntee_code_xwalk.csv` | Code-level crosswalk: raw code to NTEE (typos, an undocumented IRS code, chapter families) |
| `reference/xwalk/ntee_ein_xwalk.csv` | Org-level crosswalk: EIN (+ raw code) to NTEE, from org history and mission review |
| `reference/lookups/` | NCCS lookup tables (NTEE codes, NTEE-V2 subsectors, legacy 5-character crosswalk, …) |
| `reference/irs_eo_info/` | IRS EO BMF codebook (January 2026) and its NTEE list |
| `output/reviewer_bundle/` | Review queue: one row per EIN with the evidence needed to decide a code (CSV and XLSX) |
| `output/mission_review/` | Mission-statement reviews of invalid, specialty and resolved codes |
| `output/adjudication/` | Blind test of rules for conflicting codes; workflow counts by lane |
| `output/NN_*.csv` | Numbered audit tables cited in the report |
| `inventory/` | Every source URL with HTTP status and size, plus SHA-256 hashes |

## The final product: best code per EIN

`scripts/19_ntee_best.R` builds table `ntee_best`: one row for each of the 3,749,614 EINs in the BMF panel. The repo has the compact file `output/ntee_best/ntee_best_compact_v2-2026-12-17.parquet` (25 MB). The full file adds labels, code history and candidates (60 MB) and is rebuilt by the script.

| Column | Description |
|---|---|
| `category` | Workflow category (below) |
| `best_ntee` | Best 3-character NTEE code; `NA` when there is none |
| `nteev2` | NTEE-V2 code `SUBSECTOR-CODE-TYPE`, e.g. `EDU-B70-RG` |
| `org_type` | `RG`, or a specialty type (`MS`, `MM`, `PA`, `AA`, `NS`, `MT`, `RP`) taken from the latest raw code for that field |
| `method` | How the code was picked: single code, hybrid rule (and which branch), mission review, crosswalk, … |
| `confidence` | `high`, `medium`, `low` or `none` |
| `flag_reason` | Why the row needs review; empty for category 1 |
| `has_mission` | Whether an e-file mission statement exists |
| `best_ntee_label`, `code_history`, `candidates` | Full file only: description, run-length history `B25{2003-2008};;…`, candidate codes |

| Category | EINs | % |
|---|---|---|
| 1 Automatic, high confidence | 3,330,187 | 88.8 |
| 2 Automatic temporary fix, flagged for review (medium and low) | 312,223 | 8.3 |
| 3 Queue: mission available, no usable code | 290 | <0.1 |
| 4 Flag: no usable code, no mission | 106,914 | 2.9 |

Category 3 started at 8,914 orgs. Each one's mission was reviewed and coded (`output/mission_review/reviewed_cat3.csv`; scripts `20`–`21`): 3,170 high confidence moved to category 1, 5,454 medium or low moved to category 2, and 290 with missions too vague to code ("see Schedule O", "N/A") remain. A 45-row spot-check found all high-confidence codes correct and 14 of 15 medium ones defensible.

Category 1 is single-code orgs, conflicts within one major group, conflicts settled by the 501(c) subsection rule, and high-confidence crosswalk or mission-review fixes. Category 2 is mostly conflicts across major groups that the subsection rule doesn't settle (about 60% acceptable in the 2,000-org pilot); about 40% of them have mission or program text to review.

Version 2 (2026-12-17) made three changes:

- **Subsection rule:** applied to all conflicts. It picks the candidate the 501(c) subsection implies, e.g. J40 for a 501(c)(5); it is 94% acceptable when it fires.
- **Reviewed answers:** loaded for the 2,000 pilot orgs, using mission + programs where available.
- **Padded-only codes:** orgs whose only code is a padded specialty code moved from high to medium.

**How every step was decided, with the evidence, is in the workflow guide: [`docs/workflow_guide.qmd`](docs/workflow_guide.qmd)** (rendered: `docs/workflow_guide.html`).

Where NCCS published a real code (not Z99) in its 2026-07 NTEE-V2, category 1 matches it 94% on the full code and 99.97% on the major group. A further 488k category-1 orgs that NCCS codes Z99 get a code here from their history.

## Converting codes to NTEE-V2

```r
source("scripts/nteev2_clean.R")

# legacy NCCS files: NTEECC plus the same-row NTEEFINAL
out <- nteev2_clean(bmf$NTEECC, source_type = "legacy_nteecc",
                    companion = bmf$NTEEFINAL, ein = bmf$EIN)

# IRS BMF
out <- nteev2_clean(irs$NTEE_CD, source_type = "irs", ein = irs$EIN)
```

Each input row returns:

| Column | Description |
|---|---|
| `ntee_orig` | The input, unchanged |
| `ntee_std` | The normalized code |
| `ntee_kind` | One of `valid3`, `spec4`, `invalid3`, `stub`, … |
| `ntee_resolved` | The 3-character field code |
| `nteev2_org_type` | The organization type, such as `RG` or `MS` |
| `nteev2_subsector` | The NTEE-V2 subsector |
| `nteev2` | The full code, e.g. `EDU-B70-MS` |
| `resolution_method` | The rule that produced the code |
| `resolution_confidence` | `high`, `medium`, `low` or `none` |

Missing input stays `NA`; NCCS emits `UNU-Z99-RG` instead.

Rules apply in order:
1. Valid code (common codes 01–19 map to x00).
2. Valid code plus a 4th character: drop the 4th character.
3. 5-character `NTEEFINAL`.
4. 4-character specialty code with a same-row `NTEEFINAL`.
5. EIN crosswalk.
6. Code crosswalk.
7. Specialty code padded (`B117` → B70) and validated, else x00.
8. Stub padded.
9. Letter O read as zero.
10. Undefined common code → x00.
11. Otherwise unresolved.

Organizations whose code points at a university or hospital go to `UNI` or `HOS` with their own type, so specialty support orgs land there too. Filter on `nteev2_org_type == "RG"` to drop them. `scripts/14_test_nteev2_clean.R` runs 22 edge-case tests and a comparison against the NTEE-V2 NCCS publishes.

## Choosing among conflicting codes

For orgs whose history holds more than one valid code, use the **hybrid rule**:
- If one code covers at least 80% of the org's years, use it (the mode).
- Otherwise use the latest code that has held for at least 3 years.

In a blind mission review of 300 conflicted orgs, the hybrid rule gave an acceptable code 83% of the time. That's better than the mode alone (77%) or the most recent code (80%). Details are in the report and `output/adjudication/`.

## Reviewer bundle format

`output/reviewer_bundle/review_queue_*.xlsx` has one row per EIN and one sheet per queue. Text cells follow these conventions so the bundle can be parsed into JSON:

- **Code sequences:** `B25{2003-2008};;B34{2009}`, each code followed by the years it held.
- **Code lists with labels:** `A24 {description} ;; A37 {description}`. Specialty codes show type and field, as in `B117 {Single Organization Support -> Libraries}`.
- **Candidates:** `basis:CODE[confidence] | ...`.
- **Review columns:** `review_decision`, `review_decision_label`, `review_type`, `reviewer`, `reviewed_at`, `review_notes`.

## Rebuilding

The raw data (about 168 GB) and the DuckDB database (about 54 GB) are not in the repo. Requirements: R 4.5+ with `DBI`, `duckdb` and `openxlsx`, plus `curl`. Paths are set to `D:/BMF_NTEE_AUDIT`; edit `ROOT` in each script to relocate.

1. `scripts/01_download.sh` downloads every source in `inventory/source_inventory.csv`.
2. `scripts/02_load_sources.R` loads one DuckDB table per file into the `src` schema.
3. `scripts/02b_hashes.R` flags byte-identical monthly files as duplicates. It reads `inventory/sha256_all.txt`.
4. `scripts/03_build_long.R` builds the harmonized long table `bmf_long`, keeping original NTEE values.
5. `scripts/04_audit.R` produces the missingness, gap-fill and code-change tables (`output/01`–`23`).
6. `scripts/07`–`11` build the evidence ladder for invalid codes and the mission-review samples. Mission text comes from NCCS e-file tables `F9-P03-T00-MISSION` and `F9-P03-T02-PROGRAMS-EZ` (efile_v3_1, 2009–2025).
7. `scripts/12_reviewer_bundle.R` builds the reviewer bundle.
8. `scripts/13_build_xwalks.R` writes the crosswalks.
9. `scripts/15_ruling_year.R` builds the ruling-date history; ruling year = earliest date on record.
10. `scripts/16`–`18` run the conflict-rule test, the workflow counts and the mixed valid/invalid check.
11. `scripts/20`–`27` run the mission reviews, the cross-major pilot, the programs test and the merge of reviewed answers.
12. `scripts/19_ntee_best.R` builds the final per-EIN table.
13. `scripts/28_workflow_guide_tables.R` and `29_review_plan.R` produce the workflow guide's tables and the batch plan for remaining reviews. Render the guide with `quarto render docs/workflow_guide.qmd`.

Scripts `00*`, `05*`, `06*`, `profile_ntee.R` and `check_*.R` are exploratory or supporting.

## Status

The mission reviews and crosswalk decisions were made by Claude subagents reading e-file mission statements. They are marked `reviewed_by: claude-subagent …` and still need human review before production use. Confidence tiers come from spot-checks of 5–25 orgs per cell, so treat them as approximate.
