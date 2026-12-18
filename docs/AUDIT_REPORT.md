# BMF NTEE audit: are missing NTEE codes old or new gaps?

*December 16, 2026. All BMF archives from the NCCS catalog, 1989–2026,
loaded into DuckDB (`bmf_ntee_audit.duckdb`, one table per file).
Scripts are in `scripts/`; numbered tables are in `output/`.*

## Bottom line

1.  **The gaps are new.** Legacy NCCS BMF files (1989–2022) have an NTEE
    code for essentially every organization: 0% missing through 2021 and
    2.3% in 2022. The raw IRS BMF (2023-06 onward) is **30–33%
    missing**: 22–24% of 501(c)(3)s and 71–73% of other exempt
    organizations. The legacy files carried NCCS’s own coding (NTEECC,
    mostly imputed); the IRS file carries only codes the IRS assigned.
2.  **Most current gaps can be filled from history.** Of the 576,272
    orgs missing a code in the 2026-12 IRS file, **90.6% have a code in
    a legacy NCCS file**. The 54,422 that can’t be filled (9.4%) are
    almost all orgs that first appeared after 2017 and were never coded
    anywhere. The NCCS `ntee_resolved_crosswalk` agrees with this fill
    99.98% of the time.
3.  **Codes are stable within an era and shift at the seam.** Year to
    year, 1.2% of legacy transitions change the code; IRS-era codes
    almost never change. At the switch from legacy to IRS, **27% of orgs
    change code and 14% change major group**. The legacy and IRS codes
    agree on the 3-character code 73% of the time and on the major group
    86%. The commonest switches are X20→X21, N50→O52, and N↔︎O, B↔︎J and
    S↔︎Y.
4.  **Odd codes mostly carry meaning.** 4-character specialty codes like
    `B117` are truncations of NCCS’s 5-character `NTEEFINAL` (`B1170`, a
    support org for libraries). Truly invalid codes (`P72`, `052`,
    `X26`, `N5XC`…) are mostly typos or group-exemption chapter families
    that a short crosswalk fixes. None of the invalid codes appear in
    any NTEE version, old or current, including the IRS’s January 2026
    codebook.

## Workflow: how many orgs can be resolved automatically?

Every EIN in the raw BMF panel (3.75M), by situation and proposed
resolution (`output/adjudication/workflow_counts.csv`):

| Lane | EINs | % |
|----|----|----|
| **Automatic** | 3,498,955 | 93.3 |
| · single valid code ever | 2,986,400 | 79.7 |
| · conflict within one major group, hybrid rule (high) | 297,108 | 7.9 |
| · conflict across major groups, hybrid rule (medium) | 214,896 | 5.7 |
| · invalid codes only: crosswalk, history or review | 551 | \<0.1 |
| **Automatic, low confidence** (no mission to check against) | 81,266 | 2.2 |
| **Adjudication** (mission text available) | 62,479 | 1.7 |
| · conflict across majors, rules split | 53,556 | 1.4 |
| · never coded | 7,638 | 0.2 |
| · invalid codes only, little or no evidence | 1,285 | \<0.1 |
| **Unresolvable** (no usable code, no mission) | 106,914 | 2.9 |

Three caveats: - “Invalid codes only” here includes orgs whose only
valid code is Z99 (unknown). - 4-character specialty codes count toward
an org’s code history: through same-row `NTEEFINAL` in legacy years, and
as the padded field (when it’s a valid code) in IRS years. - Every
conflict-class EIN can be resolved automatically. The split between
automatic and adjudication only controls which ones get human review.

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

## Conflicting codes: which one is right?

**646,816 orgs (17.8%)** have more than one valid field code over their
history: 297,108 within one major group and 349,708 across groups. To
test rules for choosing among them, a reviewer looked at 300 conflicted
orgs (stratified sample) with only the mission statement and the
shuffled candidate codes; no years or counts were shown. The reviewer
marked every candidate that fit.

| Rule | Acceptable code | Exact best code |
|----|----|----|
| Mode over org-years | 77% | 47% |
| Most recent | 80% | 48% |
| Stable recent (latest run ≥ 3 yrs, else mode) | 80% | 47% |
| **Hybrid: mode if it holds ≥ 80% of years, else stable recent** | **83%** | **55%** |

- Neither mode nor most-recent wins everywhere. When one code dominates
  (mode share ≥ 0.8), the mode is right more often (83% vs 72%). When no
  code dominates, the most recent is right more often (89% vs 65%). The
  hybrid rule takes the better of the two in each case.
- **Conflicts within one major group are mostly hierarchical:** B20 vs
  B25, x00 vs a specific code, parent vs child. The hybrid rule gives an
  acceptable code 84–95% of the time.
- **Conflicts across major groups are harder:** 75–80% acceptable
  whatever the rules say. Many are defensible “type vs program” pairs
  (S41 trade association vs G90 field; S80 service club vs field; X20
  faith-based vs service code). Others are clear errors from name
  word-matching (G43 “Heart” for Camp Big Heart).
- **In 7% of conflicted orgs no candidate fits the mission.** Typical
  cases: labor unions offered no J40, professional societies no x03,
  VEBAs Y20 instead of Y43.
- **Rule agreement doesn’t predict accuracy across majors:** split cases
  scored about as well as agreeing ones (80% vs 75%). So the remaining
  ~20% error in cross-major conflicts is spread evenly. Reviewing more
  cross-major cases would need a mission-based classifier, not a human
  queue.

**Update from a 2,000-org pilot**
(`output/adjudication/pilot2k/PILOT_SUMMARY.md`): on cross-major
conflicts with a mission, the hybrid rule’s code is acceptable only
**60%** of the time; the 75–80% above came from about 150 cross-major
orgs and was too optimistic. At least one historical candidate is
acceptable 88% of the time. A subsection rule (e.g. 501(c)(5) → J40,
(c)(9) → Y43, (c)(13) → Y50) raises non-501(c)(3)s from 60% to 82%.
501(c)(3)s stay at 60% under every rule, so mission review is the only
way to reach the 88% ceiling for them.

**Program text helps mission review**
(`output/adjudication/programs_test/PROGRAMS_TEST_SUMMARY.md`). On 800
of these orgs, adding the Form 990 program service accomplishments (Part
III 4a–4c) to the mission put about 7 percentage points more orgs on the
right code, as judged by an arbiter. The arbiter backed the
program-informed answer in 75 of 127 disagreements and the mission-only
answer in 19. Uncoded orgs (“none”) fell from 20 to 3. Program text
exists for 63% of category 2 orgs with a mission, so later reviews
should include it.

**A cheaper model doesn’t work for coding**
(`output/adjudication/calibration/CALIBRATION_SUMMARY.md`). On the same
800 orgs, Haiku was about 7 points worse than Sonnet: a blind arbiter
backed Sonnet in 81 of 121 disagreements and Haiku in 23. Haiku mostly
kept an org’s historical code where a better code existed outside the
candidates. Remaining reviews use Sonnet.

## Invalid and ambiguous codes

- **10,143 orgs have a single code over their history, and it’s
  invalid.** 94% of these are 4-character specialty codes, which are
  resolvable; about 580 are truly invalid.
- **120,389 orgs mix valid and invalid codes.** For these, **using only
  the valid codes is the right fix for truly invalid codes but not for
  specialty codes** (`output/31_mixed_valid_invalid.csv`):
  - **Truly invalid codes** (typos, stubs, Z0x placeholders; about 9k
    orgs): the valid history agrees with the resolved invalid code
    78–95% of the time. Dropping them is fine.
  - **4-character specialty codes** (111k orgs, 93% of the mixed group):
    these aren’t errors. They identify a support org (type MS, MM, AA…)
    and the field it serves. Using the valid codes alone **loses the org
    type every time** and matches the field only 32–75% of the time.
    Resolve them instead: `NTEEFINAL` first, then padding, then x00.
- **The evidence ladder for ambiguous codes**, from most to least
  reliable:
  1.  same-row `NTEEFINAL`;
  2.  the org’s `NTEEFINAL` in other years;
  3.  its IRS code;
  4.  its other legacy codes;
  5.  padding.

  In the mission spot-check these were 96%, 91%, 88%, 78% and 88% right
  or close respectively; padding is only 44% exact.
- **The code-level crosswalk** (`reference/xwalk/ntee_code_xwalk.csv`,
  10 rules) handles the recurring invalid codes:
  - `P72` → P70, supervised and sober-living residences. It’s an
    undocumented IRS code still being assigned in 2026.
  - `052` → O52 (4-H clubs, a letter O keyed as a zero).
  - `X26` → K26 (beekeepers).
  - `N5XC` → N50 (doll clubs).
  - `P2C` → P40 (MOMS Clubs).
- **The org-level crosswalk** (`ntee_ein_xwalk.csv`) has 107,023
  decisions from history and mission review. Each row records its
  method, evidence, confidence and reviewer.

## Ruling dates

- **250,013 EINs (7%) have a ruling year that changes** across BMF
  files. This analysis uses the earliest year
  ([`min()`](https://rdrr.io/r/base/Extremes.html)), on the reasoning
  that the IRS overwrites the date when it reviews a file.
- 87% of changes only move later, so
  [`min()`](https://rdrr.io/r/base/Extremes.html) returns the original
  date.
- About 29k orgs move to an older date (194012, 194603, 195210…) that
  looks like a group-exemption ruling date. For those,
  [`min()`](https://rdrr.io/r/base/Extremes.html) returns the parent’s
  ruling year; the analysis keeps it anyway.
- The NCCS unified BMF matches
  [`min()`](https://rdrr.io/r/base/Extremes.html) for 86.5% of orgs. For
  216,153 orgs (5.8%) it uses the latest date instead, a median 14 years
  later.

## Data sources and checks

- **Files:** all 287 catalog URLs were checked; 258 were downloaded (168
  GB) and 256 loaded.
- **Duplicates:** 7 files are byte-identical to the previous month (same
  SHA-256) and are excluded from the panel: raw IRS 2024-02, 2025-02,
  2025-11, 2026-02, and the matching processed files.
- **Raw IRS gap:** no raw IRS monthly files exist before 2023-06.
- **Read rejects:** none. The 2017-12 legacy file needed a lenient CSV
  parser.
- **NTEE-V2:** `scripts/nteev2_clean.R` converts legacy NTEECC (with
  `NTEEFINAL`), legacy `NTEEFINAL` or IRS NTEE_CD. All 22 edge-case
  tests pass. On 3.8M real rows it matches NCCS’s published NTEE-V2 100%
  wherever the input is a valid code, and differs only on the edge cases
  above, by design. Missing input stays missing; NCCS emits
  `UNU-Z99-RG`.

## Files

| Path | What it holds |
|----|----|
| `output/01`–`23` | Missingness, gap fill and code-change audit |
| `output/27*`, `28` | Evidence ladder and confidence by fix |
| `output/29*` | Ruling dates |
| `output/30`, `31` | NTEE-V2 converter validation; mixed valid and invalid codes |
| `output/adjudication/` | Conflict rule test and workflow counts |
| `output/mission_review/` | All mission reviews |
| `output/reviewer_bundle/` | One row per EIN for review; the full CSV is rebuilt by `scripts/12_reviewer_bundle.R` |
| `reference/xwalk/` | Code-level and org-level crosswalks |
| `output/nteev2_edge_case_rules.md` | NCCS vs fiscal NTEE-V2 rule differences |

Not committed: `raw/` (downloads), `bmf_ntee_audit.duckdb` (54 GB),
`tmp/`, `logs/`.
