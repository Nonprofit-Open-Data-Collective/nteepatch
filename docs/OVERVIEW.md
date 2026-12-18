# nteepatch: project overview

This page maps the whole repository: the audit, the pipeline and the R
package. The package README is
[README.md](https://nonprofit-open-data-collective.github.io/nteepatch/README.md).

A proposed workflow for fixing invalid, conflicting and missing NTEE
codes in the IRS Business Master File (BMF). It is built on an audit of
every BMF archive NCCS publishes, 1989–2026.

The full findings are in
[AUDIT_REPORT.md](https://nonprofit-open-data-collective.github.io/nteepatch/AUDIT_REPORT.md).
In short:

- **Missing codes are a new gap.** Legacy NCCS BMF files have a code for
  nearly every organization. The raw IRS BMF (2023 onward) is 30–33%
  missing.
- **History fills most of it.** 90.6% of orgs missing a code today have
  one in a legacy NCCS file.
- **89.6% of EINs get a high-confidence code and 7.6% a flagged (medium
  or low) code.** Codes come from a single valid code, crosswalks, the
  subsection and hybrid rules, and LLM review of mission and Form 990
  program text for every conflicted or weakly coded org that has text.
  2.9% have no usable code and no text.

## What’s here

| Path | Contents |
|----|----|
| [`PIPELINE.md`](https://nonprofit-open-data-collective.github.io/nteepatch/PIPELINE.md) | **The pipeline map**: sources → database → audit → EIN profile → routing → crosswalks → solution → deliverables, with scripts, inputs and outputs per stage |
| [`DELIVERABLES.md`](https://nonprofit-open-data-collective.github.io/nteepatch/DELIVERABLES.md) | What the pipeline delivers and how well each fix works |
| `R/`, `data/`, `inst/`, … | **R package `nteepatch`** (at the root; see [README.md](https://nonprofit-open-data-collective.github.io/nteepatch/README.md)): `ntee_best` for every EIN, [`ntee_lookup()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_lookup.md), [`nteev2_clean()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteev2_clean.md), crosswalks, labeled review sets, rule evidence, prompts |
| [`analysis/guide/workflow_guide.qmd`](https://nonprofit-open-data-collective.github.io/nteepatch/analysis/guide/workflow_guide.qmd) | Method guide: routing into five scenarios, evidence and decision rule for each |
| [`inst/prompts/`](https://nonprofit-open-data-collective.github.io/nteepatch/inst/prompts/) | LLM adjudication briefs and how review waves are batched, run and merged |
| `sources/` | Source manifest: every input file with URL, update policy and SHA-256; fetch logs |
| `run_pipeline.R` | Runs one pipeline stage, or all automatic stages |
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

`scripts/19_ntee_best.R` builds table `ntee_best`: one row for each of
the 3,749,614 EINs in the BMF panel. The repo has the compact file
`output/ntee_best/ntee_best_compact_v4-2026-12-17.parquet` (25 MB). The
full file adds labels, code history and candidates (60 MB) and is
rebuilt by the script.

| Column | Description |
|----|----|
| `category` | Workflow category (below) |
| `best_ntee` | Best 3-character NTEE code; `NA` when there is none |
| `nteev2` | NTEE-V2 code `SUBSECTOR-CODE-TYPE`, e.g. `EDU-B70-RG` |
| `org_type` | `RG`, or a specialty type (`MS`, `MM`, `PA`, `AA`, `NS`, `MT`, `RP`) taken from the latest raw code for that field |
| `method` | How the code was picked: single code, hybrid rule (and which branch), mission review, crosswalk, … |
| `confidence` | `high`, `medium`, `low` or `none` |
| `flag_reason` | Why the row needs review; empty for category 1 |
| `has_mission` | Whether an e-file mission statement exists |
| `best_ntee_label`, `code_history`, `candidates` | Full file only: description, run-length history `B25{2003-2008};;…`, candidate codes |

| Category | EINs | % |
|----|----|----|
| 1 Automatic, high confidence | 3,359,121 | 89.6 |
| 2 Automatic temporary fix, flagged for review (medium and low) | 283,327 | 7.6 |
| 3 Queue: mission available, no usable code | 252 | \<0.1 |
| 4 Flag: no usable code, no mission | 106,914 | 2.9 |

Category 3 started at 8,914 orgs. Each one’s mission was reviewed and
coded (`output/mission_review/reviewed_cat3.csv`; scripts `20`–`21`):
3,170 high confidence moved to category 1, 5,454 medium or low moved to
category 2, and 290 with missions too vague to code (“see Schedule O”,
“N/A”) remain. A 45-row spot-check found all high-confidence codes
correct and 14 of 15 medium ones defensible.

Category 1 is single-code orgs, conflicts within one major group,
conflicts settled by the 501(c) subsection rule, and high-confidence
crosswalk or mission-review fixes. Category 2 is mostly conflicts across
major groups that the subsection rule doesn’t settle (about 60%
acceptable in the 2,000-org pilot).

**Version 4 (2026-12-17): the leftovers.** 1,762 orgs went through W1–W3
without a code because their text said “N/A”, “none” or “see Schedule
O”. Two more passes finished them. **W5** re-reviewed the 402 whose
Schedule O statements describe their mission or programs: 357 coded
(spot-check 30 of 30). **W6** coded the other 1,360 from the name and
subsection alone, capped at medium confidence, after a test on 120
labeled pilot orgs found name-only codes acceptable 74% of the time
against 50% for the hybrid rule on the same orgs: 465 coded (spot-check
29 of 30). The 936 that neither pass could code keep their rule-based
code and join W4, the orgs with no usable text.

**Version 3 (2026-12-17): review waves W1–W3.** Every flagged org with
mission or program text was coded from that text by LLM review: 110,246
EINs in three waves, briefed by problem (`inst/prompts/`). Spot-checks
found 586 of 608 re-judged answers acceptable (96.4%). Reviewed answers
now outrank the rules and earlier mission-only reviews, and a reviewer’s
write-in code beats its candidate pick (arbiter: 49 better, 11 tie, 0
worse on 60 rows). What remains in category 2 are cross-major conflicts
with **no** text (about 192k, hybrid rule) plus reviewed codes rated
medium or low. Details:
[DELIVERABLES.md](https://nonprofit-open-data-collective.github.io/nteepatch/DELIVERABLES.md).

Version 2 (2026-12-17) made three changes:

- **Subsection rule:** applied to all conflicts. It picks the candidate
  the 501(c) subsection implies, e.g. J40 for a 501(c)(5); it is 94%
  acceptable when it fires.
- **Reviewed answers:** loaded for the 2,000 pilot orgs, using mission +
  programs where available.
- **Padded-only codes:** orgs whose only code is a padded specialty code
  moved from high to medium.

**How every step was decided, with the evidence, is in the workflow
guide:
[`analysis/guide/workflow_guide.qmd`](https://nonprofit-open-data-collective.github.io/nteepatch/analysis/guide/workflow_guide.qmd)**
(rendered: `analysis/guide/workflow_guide.html`).

Where NCCS published a real code (not Z99) in its 2026-07 NTEE-V2,
category 1 matches it 94% on the full code and 99.97% on the major
group. A further 488k category-1 orgs that NCCS codes Z99 get a code
here from their history.

## Converting codes to NTEE-V2

``` r
source("scripts/nteev2_clean.R")

# legacy NCCS files: NTEECC plus the same-row NTEEFINAL
out <- nteev2_clean(bmf$NTEECC, source_type = "legacy_nteecc",
                    companion = bmf$NTEEFINAL, ein = bmf$EIN)

# IRS BMF
out <- nteev2_clean(irs$NTEE_CD, source_type = "irs", ein = irs$EIN)
```

Each input row returns:

| Column                  | Description                                     |
|-------------------------|-------------------------------------------------|
| `ntee_orig`             | The input, unchanged                            |
| `ntee_std`              | The normalized code                             |
| `ntee_kind`             | One of `valid3`, `spec4`, `invalid3`, `stub`, … |
| `ntee_resolved`         | The 3-character field code                      |
| `nteev2_org_type`       | The organization type, such as `RG` or `MS`     |
| `nteev2_subsector`      | The NTEE-V2 subsector                           |
| `nteev2`                | The full code, e.g. `EDU-B70-MS`                |
| `resolution_method`     | The rule that produced the code                 |
| `resolution_confidence` | `high`, `medium`, `low` or `none`               |

Missing input stays `NA`; NCCS emits `UNU-Z99-RG` instead.

Rules apply in order: 1. Valid code (common codes 01–19 map to x00). 2.
Valid code plus a 4th character: drop the 4th character. 3. 5-character
`NTEEFINAL`. 4. 4-character specialty code with a same-row `NTEEFINAL`.
5. EIN crosswalk. 6. Code crosswalk. 7. Specialty code padded (`B117` →
B70) and validated, else x00. 8. Stub padded. 9. Letter O read as zero.
10. Undefined common code → x00. 11. Otherwise unresolved.

Organizations whose code points at a university or hospital go to `UNI`
or `HOS` with their own type, so specialty support orgs land there too.
Filter on `nteev2_org_type == "RG"` to drop them.
`scripts/14_test_nteev2_clean.R` runs 22 edge-case tests and a
comparison against the NTEE-V2 NCCS publishes.

## Choosing among conflicting codes

For orgs whose history holds more than one valid code, use the **hybrid
rule**: - If one code covers at least 80% of the org’s years, use it
(the mode). - Otherwise use the latest code that has held for at least 3
years.

In a blind mission review of 300 conflicted orgs, the hybrid rule gave
an acceptable code 83% of the time. That’s better than the mode alone
(77%) or the most recent code (80%). Details are in the report and
`output/adjudication/`.

## Reviewer bundle format

`output/reviewer_bundle/review_queue_*.xlsx` has one row per EIN and one
sheet per queue. Text cells follow these conventions so the bundle can
be parsed into JSON:

- **Code sequences:** `B25{2003-2008};;B34{2009}`, each code followed by
  the years it held.
- **Code lists with labels:** `A24 {description} ;; A37 {description}`.
  Specialty codes show type and field, as in
  `B117 {Single Organization Support -> Libraries}`.
- **Candidates:** `basis:CODE[confidence] | ...`.
- **Review columns:** `review_decision`, `review_decision_label`,
  `review_type`, `reviewer`, `reviewed_at`, `review_notes`.

## Rebuilding

See
[PIPELINE.md](https://nonprofit-open-data-collective.github.io/nteepatch/PIPELINE.md).
In short, from the repository root, with R 4.3+ and `DBI`, `duckdb`,
`arrow`, `data.table`, `digest`:

    Rscript scripts/01_fetch_sources.R check     # what is new or changed since the manifest
    Rscript scripts/01_fetch_sources.R download  # fetch it; hashes logged in sources/fetch_log/
    Rscript scripts/00_source_manifest.R         # refresh the manifest
    Rscript run_pipeline.R all                   # stages A-F, validation, package data

LLM review waves are run separately
([inst/prompts/README.md](https://nonprofit-open-data-collective.github.io/nteepatch/inst/prompts/README.md)).
Paths are set to `D:/BMF_NTEE_AUDIT`; edit `ROOT` in each script to
relocate. Exploratory and one-off scripts are in `scripts/explore/`.

## Status

The mission reviews and crosswalk decisions were made by Claude
subagents reading e-file mission statements. They are marked
`reviewed_by: claude-subagent …` and still need human review before
production use. Confidence tiers come from spot-checks of 5–25 orgs per
cell, so treat them as approximate.
