# Best-guess NTEE codes for every EIN: workflow guide

# Best-guess NTEE codes for every EIN: workflow guide

Inputs, decision rules, evidence and results for `ntee_best`
(v4-2026-12-17)

Published

December 17, 2026

## 1 What this document covers

`ntee_best` holds one row for each of the **3,749,614** EINs that appear
in any IRS or NCCS Business Master File (BMF) from 1989 to 2026. Each
row has:

- the best-guess NTEE code and its NTEE-V2 form;
- the method that picked it;
- a confidence level;
- a workflow category that says what happens next.

This guide documents how the table is built, in three parts:

1.  **Inputs and the EIN profile**: how every BMF record is classified
    and condensed into one code history per organization.
2.  **Routing**: how each EIN is sent to one of five scenarios,
    according to the state of its code history.
3.  **Decision rules by scenario**: for each scenario, the evidence used
    and the rule that follows from it, with results.

The last sections cover the NTEE-V2 converter, how the LLM review waves
were run and checked, and how to reproduce the build.

Note

All mission reviews, crosswalk decisions and arbiter verdicts described
here were made by Claude subagents (AI), not people. They are tagged
`claude-subagent …` in the data. Spot-checks support them, but they need
human review before production use.

### 1.1 The product

| Category                           |      EINs |     % |
|:-----------------------------------|----------:|------:|
| 1 automatic, high confidence       | 3,359,121 | 89.59 |
| 2 automatic temporary, flagged     |   283,327 |  7.56 |
| 3 queue: mission, no usable code   |       252 |  0.01 |
| 4 flag: no usable code, no mission |   106,914 |  2.85 |

- **Category 1** codes are used as is.
- **Category 2** codes are usable temporary fixes, flagged for review.
- **Category 3** orgs have text, but the text is too vague to code.
- **Category 4** orgs have neither a usable code nor any text.

Every row records `method` (the path taken) and `confidence` (`high`,
`medium`, `low` or `none`).

## 2 Inputs

### 2.1 BMF files

All BMF archives in the NCCS catalog were downloaded and loaded into
DuckDB, one table per file. Seven monthly files that are byte-identical
to the previous month were dropped. The files were stacked into one long
table, `bmf_long`, with **original NTEE values kept verbatim**: odd
codes carry meaning and are decoded later, never overwritten.

| Family                 | Files | First   | Last    |        Rows |      EINs |
|:-----------------------|------:|:--------|:--------|------------:|----------:|
| irs_current            |     4 | 2026-12 | 2026-12 |   1,990,059 | 1,990,059 |
| nccs_processed_current |    35 | 2023-06 | 2026-07 |  65,478,669 | 2,219,359 |
| nccs_processed_legacy  |    86 | 1989-06 | 2022-08 | 124,912,708 | 3,286,006 |
| raw_irs_monthly        |    40 | 2023-06 | 2026-12 |  75,169,283 | 2,272,821 |
| raw_nccs_legacy        |    88 | 1989-06 | 2022-08 | 128,005,191 | 3,286,019 |
| unified                |     1 | 1989-06 | 2026-12 |   3,749,519 | 3,749,519 |

- **Legacy NCCS files (1989–2022)** carry NCCS’s `NTEECC`, plus
  `NTEEFINAL`, a 5-character code with the organization type.
- **Raw IRS files (2023 onward)** carry the IRS `NTEE_CD`.
- **The NCCS processed and unified files** are used only for comparison,
  not as code sources.

### 2.2 E-file text

From the NCCS e-file tables (efile_v3_1, tax years 2009–2025), the
latest filing per EIN supplies:

- **Mission**: Form 990 Part III line 1 (`F9-P03-T00-MISSION`), or the
  990-EZ program description (`F9-P03-T02-PROGRAMS-EZ`).
- **Programs**: Form 990 Part III lines 4a–4c
  (`F9-P03-T00-PROGRAM-ONE/TWO/THREE`), up to three program descriptions
  with expense. This text exists for 488,506 EINs, the full-990 filers.

### 2.3 Reference tables

- The NCCS NTEE code lookup (`reference/lookups/ntee_code.csv`) and
  major groups.
- The legacy 5-character `NTEEFINAL` crosswalk.
- The IRS EO BMF codebook (January 2026).
- A code-level crosswalk built here
  (`reference/xwalk/ntee_code_xwalk.csv`).

## 3 Building the EIN profile

### 3.1 Step 1: classify every code observation

Each EIN × file observation of an NTEE code (table `rc_obs`, 195,621,644
rows from the legacy `NTEECC` and IRS `NTEE_CD` columns) is classified
by form:

| Kind | Observations | EINs | Definition |
|:---|---:|---:|:---|
| valid3 | 163,583,386 | 3,659,769 | Valid 3-character code in the NTEE lookup (B25, X20) |
| missing | 21,418,403 | 653,222 | Blank |
| spec4 | 4,826,407 | 121,337 | 4-character specialty code: major letter + common code 01-19 + field digit (B117 = B, 11 single-org support, 7 -\> B70) |
| valid3mod | 4,581,876 | 135,559 | Valid code plus a 4th character added by the IRS (E22I, B70Z) |
| five | 940,230 | 74,919 | Legacy 5-character NTEEFINAL (B1170 = B70, single-org support) |
| invalid4 | 235,396 | 6,920 | 4-character code that is not a specialty code (N5XC, G8XZ) |
| invalid3 | 24,574 | 1,543 | 3-character code not in any NTEE version (P72, X26) |
| stub | 8,110 | 274 | 2-character code (B2, X2) |
| undef3 | 2,437 | 1,999 | Undefined common code (Z03, N04, L18) |
| nonalpha | 825 | 68 | Starts with a digit (052, 050) |

### 3.2 Step 2: resolve each observation to a field

Every non-missing observation is mapped to a 3-character field code,
plus an org type where the code carries one:

| Kind | Resolution |
|----|----|
| `valid3` | Used as is. Z99 (“unknown”) counts as no code. |
| `valid3mod` | 4th character dropped. |
| `five` | Field and type decoded from `NTEEFINAL`. |
| `spec4` | Legacy rows: decoded with the same-row `NTEEFINAL`. IRS rows: padded (`B117` → B70), kept if the padded code is valid. |
| `invalid*`, `stub`, `undef3`, `nonalpha` | Dropped from the history when the org has valid codes. Orgs with nothing else use the evidence ladder, crosswalk or mission review (scenarios 2, 3 and 5). |

The specialty type comes from the common-code digits:

| Digits | Type                                          |
|--------|-----------------------------------------------|
| 01     | `AA` (alliance or advocacy)                   |
| 02     | `MT` (management and technical assistance)    |
| 03     | `PA` (professional association)               |
| 05     | `RP` (research)                               |
| 11     | `MS` (single-organization support)            |
| 12     | `MM` (fundraising for multiple organizations) |
| 19     | `NS` (other support)                          |
| none   | `RG` (regular)                                |

### 3.3 Step 3: one code history per EIN

Resolved fields are reduced to one value per EIN-year (table
`adj_years`), then summarized per EIN (table `adj_ein`):

- **Distinct fields and major groups:** these set the conflict class:
  `single`, `conflict: same major` or `conflict: different majors`.
- **Run-length history:** e.g. `B25{2003-2008};;B34{2009-2026}`.
- **Rule answers:** the mode, its share of years, the most recent code,
  and the latest code held 3 or more years.
- **Candidates:** the list of distinct fields.

The median EIN is observed in 10 distinct years; 26% are observed in 20
years or more. That depth is what makes history-based fixes possible.

## 4 Routing: five scenarios

Each EIN is sent down the first branch that matches:

``` mermaid
flowchart TD
  A[EIN profile] --> B{Any usable code<br/>in history?}
  B -- no --> S5[5 None]
  B -- yes --> C{How many distinct<br/>valid fields?}
  C -- "2 or more" --> S4[4 Inconsistent]
  C -- one --> D{Every observed code a<br/>valid 3-character code?}
  D -- yes --> S1[1 Consistent and valid]
  D -- no --> E{Odd codes decoded by a<br/>deterministic rule, or field<br/>confirmed by a valid code?}
  E -- yes --> S2[2 Invalid, reliable fix]
  E -- no --> S3[3 Invalid, weaker fix]
```

Orgs whose only codes are invalid also follow this logic. They enter
scenario 2 when their fix is high confidence (a crosswalk or mission
review), and scenario 3 otherwise.

| Scenario                |      EINs | %      |
|:------------------------|----------:|:-------|
| 1 consistent, valid     | 2,868,035 | 76.49% |
| 2 invalid, reliable fix |   114,033 | 3.04%  |
| 3 invalid, weaker fix   |     4,783 | 0.13%  |
| 4 inconsistent          |   646,816 | 17.25% |
| 5 none                  |   115,947 | 3.09%  |

| Scenario                | Category 1 | Category 2 | Category 3 | Category 4 |
|:------------------------|-----------:|-----------:|-----------:|-----------:|
| 1 consistent, valid     |  2,868,035 |          0 |          0 |          0 |
| 2 invalid, reliable fix |    113,851 |        182 |          0 |          0 |
| 3 invalid, weaker fix   |         27 |      4,756 |          0 |          0 |
| 4 inconsistent          |    373,644 |    273,172 |          0 |          0 |
| 5 none                  |      3,564 |      5,217 |        252 |    106,914 |

Scenario describes the state of an org’s code history; category
describes what happens next. The cross-tab above shows how they relate.
Most inconsistent orgs still land in category 1, because their conflict
is resolvable with high confidence.

## 5 Scenario 1: consistent and valid

**Definition.** Every code ever observed for the org is a valid
3-character code, and all of them are the same field: 2,868,035 EINs
(76.49%).

**Evidence.**

- Codes are stable within an era. Year to year, 1.2% of legacy
  transitions change the code; IRS-era codes almost never change.
- Where NCCS published a real code (not Z99) in its 2026-07 NTEE-V2,
  category 1 matches it 94% on the full code and 99.97% on the major
  group.
- 488k category 1 orgs that NCCS codes as Z99 (unknown) get a code here
  from their own history. Most are orgs missing from today’s IRS file
  that carried a code in a legacy file: 90.6% of orgs missing a code in
  the 2026-12 IRS file have one in a legacy NCCS file.

**Rule.** Use the code. The org type is taken from the latest raw code
for that field.

**Result.** All 2,868,035 are category 1, high confidence, method
`single code in history`.

## 6 Scenario 2: invalid codes, reliable fix

**Definition.** The org has one field, but some observed codes were not
standard 3-character codes. They were decoded by a deterministic rule,
or the field is confirmed by a valid code: 114,033 EINs.

| Path | EINs | % also with a valid 3-character code |
|:---|---:|---:|
| 4th-character modifier dropped | 84,028 | 97.4 |
| code-level crosswalk | 66 | 0.0 |
| invalid code dropped, valid history used | 6,617 | 100.0 |
| mission + programs review | 199 | 99.5 |
| mission review of ambiguous code | 239 | 55.2 |
| specialty code decoded with NTEEFINAL | 20,654 | 63.6 |
| specialty code padded, confirmed by a valid code | 2,230 | 100.0 |

### 6.1 4th-character modifiers: `E22I` → E22

- **Evidence.** The IRS appends a 4th character (a letter or digit) to
  some valid codes. Across all 133,510 orgs that have both a modified
  code and plain valid codes, the stripped code equals one of the org’s
  valid codes 71.1% of the time. The remainder are mostly orgs whose
  history changes field for other reasons; those orgs go to scenario 4.
  Among the 84,028 single-field orgs routed here, 97.4% also hold the
  stripped code as a plain valid code.
- **Rule.** Drop the 4th character, for all cases.

### 6.2 Specialty codes decoded with `NTEEFINAL`: `B117` + `B1170` → B70, type MS

- **Evidence.**
  - In legacy files, the same-row 5-character `NTEEFINAL` extends the
    4-character code in 99.99% of 3.96 million rows (`output/27b`).
  - A mission check rated the `NTEEFINAL` decode acceptable in 96% of
    sampled orgs: same-row `NTEEFINAL` 96% (76% exact), `NTEEFINAL` from
    another year 96% (80% exact).
  - Dropping specialty codes and using only the valid codes would **lose
    the org type every time**, and matches the field only 32–75% of the
    time (`output/31`).
- **Rule.** Take the field and type from `NTEEFINAL`, from the same row
  first, then from other years.

### 6.3 Specialty code padded and confirmed by a valid code

- **Evidence.** Padding alone is only 44% exact (see scenario 3). These
  2,230 orgs also hold the padded field as a plain valid code, which
  confirms it.
- **Rule.** Use the confirmed field; keep the specialty type from the
  4-character code.

### 6.4 Truly invalid code dropped, valid history used

- **Evidence.** For typos, stubs and undefined codes mixed with valid
  codes, the org’s valid history agrees with the resolved invalid code
  78–95% of the time, depending on persistence and recency
  (`output/31`). For example, a persistent invalid code that is also the
  org’s latest agrees 82–88%.
- **Rule.** Ignore the invalid observation and use the valid history:
  6,617 orgs.

### 6.5 Code-level crosswalk (high confidence): `052` → O52

Some invalid codes recur across many orgs. Each was checked against a
sample of missions and sibling orgs, then fixed with a direct
substitution for all orgs carrying it:

| Raw | Fixed | Type | Pattern | Evidence | Confidence |
|:---|:---|:---|:---|:---|:---|
| 052 | O52 |  | typo: letter O keyed as zero | 14/14 orgs are Ohio State University 4-H clubs; 3,279 sibling EINs carry O52 | high |
| X26 | K26 |  | typo: wrong major letter | 20/20 orgs are Ohio beekeepers associations | high |
| N5XC | N50 |  | chapter family | 62/62 doll collector clubs (UFDC) + 1 train club; legacy coded 49 of them N50 | high |
| P2C | P40 |  | chapter family | 265/278 named MOMS CLUB; legacy split P40 194 / P20 89 | high |
| X2 | X20 |  | truncated stub | ~90% churches | high |
| W64 | N64 |  | typo: wrong major letter | ~85% Indiana youth soccer clubs | medium |
| E66Z | E03 | PA | chapter family | 63/79 American Association of Pharmaceutical Scientists chapters + pharmacy associations | medium |
| O5 | O50 |  | truncated stub | 9 EINs, pad with 0 | high |
| B2 | B20 |  | truncated stub | 7 EINs, pad with 0 | high |
| P72 | P70 |  | undocumented IRS code | 515 EINs; ~90% supervised/sober/transitional residences; IRS still assigns it 2023-2026; NCCS legacy mapped 146 to P70; ~65% exact | medium |

- **Zero keyed for the letter O** (`052` → O52). All 14 orgs coded `052`
  are Ohio State University 4-H clubs, and 3,279 sibling EINs in the
  same group carry O52, so this crosswalk row substitutes O52 for all of
  them. The evidence is the mission check, not history: these orgs have
  no other codes. The substitution is **not** applied to other
  leading-zero codes. The other `0xx` codes (12 EINs) are too few and
  too mixed to support a rule, so they are dropped from the history like
  other invalid codes.
- **Letter O keyed for zero** is a separate rule in the converter
  ([Section 11](#sec-nteev2)): a letter O inside the digit positions
  (`O5O`, `B3O`) is read as 0, if the result is a valid code. It applies
  to only a handful of rows.
- **High-confidence rows** cover typos with 100% mission agreement (X26,
  beekeepers, 20/20), chapter families (N5XC doll clubs, 62/62) and
  truncated stubs (X2, B2, O5). They are applied to all orgs and land in
  category 1. The `invalid code resolved` paths in scenario 2 come from
  these rows plus mission reviews rated high.

**Result.** All scenario 2 orgs are category 1, high confidence.

| Path                                             | Confidence | Category |   EINs |
|:-------------------------------------------------|:-----------|:---------|-------:|
| 4th-character modifier dropped                   | high       | 1        | 84,028 |
| specialty code decoded with NTEEFINAL            | high       | 1        | 20,654 |
| invalid code dropped, valid history used         | high       | 1        |  6,617 |
| specialty code padded, confirmed by a valid code | high       | 1        |  2,230 |
| mission review of ambiguous code                 | high       | 1        |    239 |
| mission + programs review                        | medium     | 2        |    164 |
| code-level crosswalk                             | high       | 1        |     66 |
| mission + programs review                        | low        | 2        |     18 |
| mission + programs review                        | high       | 1        |     17 |

## 7 Scenario 3: invalid codes, weaker fix

**Definition.** The org’s code rests on a fix that a spot-check found
less reliable: 4,783 EINs. Examples are a padded specialty code with
nothing to confirm it, or an invalid-only org fixed by a medium
crosswalk, group siblings, history or mission review.

**Evidence: confidence by fix.** For each kind of odd code and each
evidence source, 25 orgs (fewer where the cell is small) were checked
against their missions (`output/28_confidence_by_fix.csv`):

| Kind | Evidence | Orgs | Checked | % exact | % acceptable | Confidence |
|:---|:---|---:|---:|---:|---:|:---|
| spec4 | same-row NTEEFINAL | 103,130 | 25 | 76 | 96 | high |
| spec4 | padded + valid | 22,971 | 25 | 44 | 88 | medium |
| invalid4 | legacy valid code same EIN | 5,723 | 25 | 64 | 100 | medium |
| spec4 | NTEEFINAL other year | 4,975 | 25 | 80 | 96 | high |
| undef3 | legacy valid code same EIN | 1,787 | 25 | 24 | 28 | low |
| invalid4 | NTEEFINAL other year | 1,101 | 25 | 80 | 96 | high |
| invalid3 | legacy valid code same EIN | 812 | 25 | 56 | 84 | medium |
| invalid3 | IRS code same EIN | 303 | 25 | 76 | 84 | medium |
| stub | legacy valid code same EIN | 188 | 25 | 92 | 96 | high |
| undef3 | IRS code same EIN | 187 | 25 | 48 | 72 | low |
| spec4 | IRS code same EIN | 80 | 25 | 100 | 100 | high |
| invalid4 | IRS code same EIN | 72 | 25 | 64 | 92 | medium |
| invalid3 | NTEEFINAL other year | 30 | 11 | 64 | 82 | low |
| nonalpha | legacy valid code same EIN | 26 | 11 | 55 | 91 | medium |
| undef3 | NTEEFINAL other year | 18 | 12 | 58 | 92 | medium |
| nonalpha | IRS code same EIN | 15 | 13 | 77 | 92 | medium |
| stub | IRS code same EIN | 15 | 8 | 62 | 88 | low |
| stub | NTEEFINAL other year | 12 | 5 | 20 | 80 | low |
| nonalpha | NTEEFINAL other year | 8 | 7 | 43 | 71 | low |

### 7.1 Padded specialty code with no confirmation: `B117` → B70 (IRS era, no `NTEEFINAL`)

- **Evidence.** In the mission check, padding was acceptable 88% of the
  time but exact only 44%. Where `NTEEFINAL` exists to compare against,
  padding matches it 62–67% of the time. The common failure is a support
  org whose padded field misses the specific field it supports.
- **Rule.** Use the padded field, with type from the common code, at
  **medium** confidence. This moves the org to category 2. Before v2
  these 3,601 orgs were wrongly counted as high confidence.

### 7.2 Medium-confidence crosswalk codes

`P72` → P70 is an undocumented IRS code still being assigned in 2026.
About 90% of its orgs are supervised or sober-living residences, but
only about 65% are an exact match. `W64` → N64 (about 85% youth soccer)
and `E66Z` → E03 PA (63 of 79 pharmacy associations) are also medium.

- **Rule.** Substitute for all orgs, but at medium confidence, so they
  stay flagged.

### 7.3 Group siblings, legacy history and mission review at medium or low

Invalid-only orgs with no crosswalk rule take one of these, in order:

1.  the modal code of their group-exemption siblings;
2.  their own legacy code;
3.  a mission review.

Each is kept at the confidence its spot-check supported.

| Path                                   | Confidence | Category |  EINs |
|:---------------------------------------|:-----------|:---------|------:|
| specialty code padded, no confirmation | medium     | 2        | 3,601 |
| mission + programs review              | low        | 2        |   586 |
| code-level crosswalk                   | medium     | 2        |   251 |
| mission + programs review              | medium     | 2        |   225 |
| mission + programs review              | high       | 1        |    27 |
| coded from name                        | medium     | 2        |    26 |
| mission review of ambiguous code       | medium     | 2        |    25 |
| group siblings                         | medium     | 2        |    15 |
| coded from name                        | low        | 2        |    13 |
| group siblings                         | low        | 2        |     8 |
| history: legacy code                   | medium     | 2        |     3 |
| mission review                         | low        | 2        |     3 |

## 8 Scenario 4: inconsistent codes

**Definition.** Two or more valid fields over the org’s history: 646,816
EINs (17.25%).

- **Within one major group (297,108):** mostly hierarchical, such as B20
  vs B25, x00 vs a specific code, or parent vs child.
- **Across major groups (349,708):** e.g. S41 vs G90, X20 vs P20, or N
  vs O.

At the 2023 seam from legacy to IRS coding, 27% of orgs changed code and
14% changed major group, so many conflicts are coding-regime changes
rather than changes in what the org does.

### 8.1 Evidence 1: rule test on 300 conflicted orgs

A reviewer saw only each org’s mission and its shuffled candidate codes,
with no years or counts, and marked every candidate that fit.

| Rule | Acceptable | Exact |
|----|----|----|
| Mode over org-years | 77% | 47% |
| Most recent | 80% | 48% |
| Stable recent (latest run of 3+ years, else mode) | 80% | 47% |
| **Hybrid: mode if it holds 80%+ of years, else stable recent** | **83%** | **55%** |

- When one code dominates, the mode is right more often (83% vs 72% for
  the most recent code).
- When no code dominates, the most recent code is right more often (89%
  vs 65%).
- **Within-major conflicts:** the hybrid rule was acceptable 84–95% of
  the time, so these are **high** confidence.

### 8.2 Evidence 2: 2,000-org pilot of cross-major conflicts

The 300-org test held only about 150 cross-major conflicts, so 2,000
more that have a mission were reviewed blind: 1,000 medium and 1,000 low
confidence.

| Rule | All (% acceptable) | Medium stratum | Low stratum |
|:---|---:|---:|---:|
| Hybrid (current) | 59.8 | 62.1 | 57.5 |
| Mode | 55.5 | 62.1 | 48.8 |
| Most recent | 57.3 | 56.2 | 58.4 |
| Stable recent | 56.5 | 55.6 | 57.5 |
| Mode, last 10 years | 55.2 | 61.8 | 48.5 |
| Longest run | 56.0 | 62.1 | 49.8 |
| Learned major-pair rule (cross-validated) | 61.2 | 64.5 | 57.8 |

- **Cross-major conflicts are harder than the small test suggested:**
  the hybrid rule is acceptable only 60% of the time.
- **The ceiling is 88%:** for 88% of orgs, at least one historical
  candidate is acceptable. For the other 12%, none of the historical
  codes fits; e.g. Elks lodges need Y41 and trade associations need S41.

### 8.3 Evidence 3: the 501(c) subsection rule

A non-501(c)(3)’s subsection often implies its code. A labor union,
501(c)(5), should be J40 whatever its history says. When one of an org’s
candidates matches the code its subsection implies, the rule takes that
candidate:

| Subsection | Preferred candidate, in order |
|------------|-------------------------------|
| 501(c)(5)  | J40, J00, any K (agriculture) |
| 501(c)(6)  | S41, S40, S00                 |
| 501(c)(7)  | N50, B83, any N               |
| 501(c)(8)  | Y41, Y40, Y42, Y00            |
| 501(c)(9)  | Y43, Y40, Y00                 |
| 501(c)(10) | Y42, Y40, Y00                 |
| 501(c)(12) | W80                           |
| 501(c)(13) | Y50                           |
| 501(c)(14) | W61                           |
| 501(c)(19) | W30, W00                      |

| Subset        | Rule       |     n | % acceptable |
|:--------------|:-----------|------:|-------------:|
| all           | hybrid     | 1,935 |         59.8 |
| all           | subsection | 1,935 |         64.8 |
| non-501(c)(3) | hybrid     |   432 |         60.2 |
| non-501(c)(3) | subsection |   432 |         82.2 |
| 501(c)(3)     | hybrid     | 1,503 |         59.7 |
| 501(c)(3)     | subsection | 1,503 |         59.7 |

- **When the rule fires,** in 308 pilot orgs, it is acceptable **94%**
  of the time: 100% for 501(c)(9), (c)(12), (c)(13) and (c)(19); 96% for
  (c)(8); 94% for (c)(5); 91% for (c)(6); 81% for (c)(7).
- **Confidence:** high, except medium for 501(c)(7) social clubs.
- **501(c)(3)s:** the rule never applies. They stay near 60% under every
  rule tried, including a learned major-pair rule.

### 8.4 Evidence 4: mission and program review

For 501(c)(3) cross-major conflicts, only reading the org’s own text
closes the gap to the 88% ceiling. The 2,000 pilot reviews are applied
directly. The 800 of them with program text were reviewed again with
programs added; see [Section 10](#sec-experiment).

### 8.5 Decision rule

1.  Within one major group: hybrid rule, high confidence.
2.  Across major groups:
    1.  a reviewed answer, if one exists (mission or mission + programs;
        reviewer’s confidence);
    2.  else the subsection rule, when a candidate matches (high; medium
        for 501(c)(7));
    3.  else the hybrid rule:
        - medium if the rule answers agree or one code holds at least
          80% of years;
        - low otherwise.

The subsection rule also applies within a major group: it picks Y41 over
Y42 for a 501(c)(8).

**Result.** The subsection rule picks the code for 81,221 conflicted
orgs; reviewed answers take precedence for the rest of the orgs it
matched. It changed the hybrid pick for 33,712 cross-major and 17,230
same-major conflicts.

| Path                                            | Confidence | Category |    EINs |
|:------------------------------------------------|:-----------|:---------|--------:|
| hybrid rule                                     | high       | 1        | 266,386 |
| hybrid rule                                     | medium     | 2        | 118,724 |
| subsection rule                                 | high       | 1        |  77,997 |
| hybrid rule                                     | low        | 2        |  72,719 |
| mission + programs review, wave W2              | medium     | 2        |  35,732 |
| mission + programs review, wave W1              | medium     | 2        |  28,470 |
| mission + programs review, wave W2              | high       | 1        |  16,791 |
| mission + programs review, wave W1              | high       | 1        |  11,606 |
| mission + programs review, wave W1              | low        | 2        |   6,296 |
| mission + programs review, wave W2              | low        | 2        |   5,742 |
| subsection rule                                 | medium     | 2        |   3,224 |
| mission review                                  | medium     | 2        |     701 |
| mission review                                  | high       | 1        |     512 |
| mission + programs review                       | medium     | 2        |     448 |
| coded from name                                 | low        | 2        |     330 |
| mission + programs review                       | high       | 1        |     252 |
| mission + programs + Schedule O review, wave W5 | medium     | 2        |     216 |
| mission review                                  | low        | 2        |     175 |
| mission + programs review, wave W3              | medium     | 2        |     165 |
| coded from name                                 | medium     | 2        |      87 |
| mission + programs review                       | low        | 2        |      76 |
| mission + programs + Schedule O review, wave W5 | high       | 1        |      70 |
| mission + programs + Schedule O review, wave W5 | low        | 2        |      62 |
| mission + programs review, wave W3              | high       | 1        |      30 |
| arbiter code                                    | medium     | 2        |       3 |
| mission + programs review, wave W3              | low        | 2        |       2 |

## 9 Scenario 5: no usable code

**Definition.** The org has no usable code in its history: 115,947 EINs.

- **Never coded:** 68,675. These are almost all orgs that first appeared
  after 2017.
- **Only invalid codes or Z99, with no evidence to fix them:** 38,239.

**Evidence and rule.** Without a code, the only evidence is the org’s
own text. Of the 8,914 such orgs with a mission, each was coded from its
name, subsection and mission. The reviewer was allowed any code in the
lookup and recorded a confidence.

- **Spot-check:** 15 high-confidence codes checked, 15 correct; 14 of 15
  medium-confidence codes defensible.
- **Fixes applied in the merge:**
  - credit unions → W61;
  - 501(c)(8) → Y41, not Y42;
  - common-code answers moved into the type field.

| Path                                | Confidence | Category |   EINs |
|:------------------------------------|:-----------|:---------|-------:|
| never coded                         | none       | 4        | 68,675 |
| no usable code                      | none       | 4        | 38,239 |
| coded from mission                  | high       | 1        |  3,170 |
| coded from mission                  | medium     | 2        |  2,086 |
| coded from mission + programs       | medium     | 2        |  1,893 |
| coded from mission                  | low        | 2        |    888 |
| coded from mission + programs       | high       | 1        |    394 |
| coded from mission + programs       | low        | 2        |    349 |
| mission reviewed: too vague to code | none       | 3        |    252 |
| coded from name                     | low        | 2        |      1 |

- **Category 4:** the 106,914 orgs with neither a code nor a mission
  have no evidence at all. They stay flagged until a filing arrives.

## 10 Mission statement vs mission + program text

Low-confidence codes, and orgs with no code, depend on reading the org’s
text. The mission statement is often vague (“charitable and educational
purposes”) or a placeholder (“See Schedule O”). The program service
accomplishments (Form 990 Part III, 4a–4c) describe what the org
actually spent money on. This test asks whether adding them improves the
code.

### 10.1 Design

- **Sample:** 800 of the 2,000 pilot orgs that have program text, 400
  medium and 400 low confidence. All are cross-major conflicts.
- **Arms:** three blind reviews of the same orgs, with the same
  candidate lists and coding brief:
  - **A:** the original pilot, mission only.
  - **C:** mission only, rerun by new reviewers. This measures
    run-to-run noise.
  - **B:** mission plus up to three programs with expense.
- **Arbiter:** a separate reviewer saw everything for the 127 orgs where
  B and C gave different, not mutually acceptable answers. The two
  answers were shown in random order, unlabeled.

### 10.2 Results

**Programs change answers beyond noise:**

| Pair                | Same code | Same major | Compatible |
|---------------------|-----------|------------|------------|
| A vs C (noise only) | 87.8%     | 92.5%      | 91.5%      |
| A vs B              | 80.5%     | 86.8%      | 84.4%      |
| C vs B              | 81.9%     | 87.4%      | 86.1%      |

**They improve the answer:** the arbiter preferred the program-informed
answer about 4 to 1.

| Subset | n | Programs better | Mission only better | Both fine | Neither |
|----|----|----|----|----|----|
| All | 127 | 75 (59%) | 19 (15%) | 30 (24%) | 3 (2%) |
| Short mission (\<100 characters) | 57 | 39 (68%) | 9 (16%) | 8 (14%) | 1 (2%) |
| Longer mission | 70 | 36 (51%) | 10 (14%) | 22 (31%) | 2 (3%) |

- **Net gain:** 56 more orgs out of 800 coded right, about **7
  percentage points**.
- **Rescued placeholders:** 18 of the 75 wins were orgs whose mission
  was a placeholder; their programs said exactly what they do.
- **Better codes from informative missions:** the gain is still about 5
  points without those 18. Example: a “family development” center whose
  largest program is a domestic-violence shelter (P43).
- **Uncoded orgs fell** from 20 to 3.
- **Programs also reveal codes outside the org’s history:** the “no
  candidate fits” share rose from 13% to 17%.
- **When programs lose,** a minor program usually pulled the code away
  from what the org mainly is; e.g. a youth-development org coded for
  its voter-registration program.

| Arm | Hybrid rule acceptable | Subsection rule acceptable | Ceiling |
|----|----|----|----|
| A (mission) | 58.4% | 63.9% | 86.9% |
| C (mission, rerun) | 58.8% | 64.9% | 86.8% |
| B (mission + programs) | 62.6% | 67.9% | 91.7% |

- **Caveat:** the arbiter saw the program text, so it shares information
  with arm B. That is the right standard, the best code given everything
  known, but it is not independent ground truth.

### 10.3 How reviewed answers enter `ntee_best`

The rule for each of the 2,000 pilot orgs
(`scripts/27_cat2_review_merge.R`):

1.  **The 800 with program text:** take the mission + programs answer.
    - Where the arbiter judged, its verdict decides: the programs answer
      when it preferred programs or rated both fine; the mission-only
      answer when it preferred that; its own code when it rated neither.
2.  **The other 1,200:** take the mission-only pilot answer.
3.  **Uninformative text** (rated `none`; 48 orgs): no reviewed answer;
    the rule-based code stays.

An answer is the reviewer’s write-in code (`none_fit_alternative`) when
one is filled, and otherwise its best candidate, with the reviewer’s
type and confidence (see [Section 12](#sec-plan) for why the write-in
wins). High-confidence answers go to category 1; medium and low stay in
category 2. In `ntee_best`, a mission + programs answer (pilot or wave)
outranks an earlier mission-only review of the same org, and both
outrank the rules.

**Implication:** program text should accompany every further review. It
exists for 63% of category 2 orgs with a mission. It also exists for
2,497 orgs already coded from mission alone (category 3 reviews at
medium or low) and for 49 of the 290 still uncoded.

## 11 NTEE-V2 conversion: what changed and where it applies

### 11.1 Two places NTEE-V2 is produced

1.  **`ntee_best$nteev2`, the final column.** It is assembled directly
    from the chosen `best_ntee` and `org_type`
    (`scripts/19_ntee_best.R`, macro `nteev2_sub`) as
    `SUBSECTOR-CODE-TYPE`:
    - **Subsector:** from the first letter of the field, with `UNI` for
      B40–B43 and B50, and `HOS` for E20–E22 and E24.
    - **Code:** the 3-character field.
    - **Type:** the org type.

    **It does not re-run any raw-code heuristics.** The source choice,
    padding, crosswalks and invalid-code handling below all happen
    upstream, when each raw observation becomes a field and type in the
    org’s history, or in the review that picked the code. By this point
    every input is already a valid field and a valid type. An org with
    no usable code gets `NA` here, not `UNU-Z99-RG`.
2.  **`nteev2_clean()`** (`scripts/nteev2_clean.R`) converts any raw
    code column row by row: one BMF file, or one raw value. It is the
    stand-alone version of the same rules. The SQL pipeline behind
    `ntee_best` applies the same rules in its own macros (`ntee_kind`,
    `spec_field`, `as_field`, …) and adds org-level evidence that a
    single row can’t see, such as other years’ `NTEEFINAL`, the org’s
    history, and reviews.

### 11.2 Rules that depend on the input source

`nteev2_clean(ntee, source_type, companion, ein)` takes the source
explicitly, because the same raw string means different things in
different files:

| `source_type` | Input | What changes |
|----|----|----|
| `legacy_nteecc` | Legacy NCCS `NTEECC`, optionally with the same-row `NTEEFINAL` as `companion` | A 4-character specialty code (`B117`) is decoded from the companion `NTEEFINAL` (`B1170` → B70, MS) **before** any padding. Without a companion it is padded. |
| `legacy_nteefinal` | Legacy 5-character `NTEEFINAL` itself | Decoded directly: letter + characters 4–5 when it is a specialty code (`I0360` → I60, PA), otherwise the first 3 characters. Codes not in the lookup fall back to the NCCS legacy 5-character crosswalk. |
| `irs` | IRS `NTEE_CD` | There is no `NTEEFINAL` in IRS files, so a companion is ignored, with a warning. A 4-character specialty code can only be padded and validated, or resolved through the EIN crosswalk built from the org’s legacy history (`ein crosswalk: history: NTEEFINAL`). |

In the `ntee_best` pipeline the same distinction holds:

- **Legacy specialty codes:** use the same-row `NTEEFINAL`, then the
  org’s `NTEEFINAL` from other years.
- **IRS-era specialty codes:** padded only, and kept only when the
  padded code is valid. They are high confidence when a plain valid code
  confirms the field, and medium otherwise (scenario 3).

### 11.3 Rule order in `nteev2_clean()`

The first rule that applies wins. Each row records `resolution_method`
and `resolution_confidence`.

| \# | Rule | Example | Confidence |
|----|----|----|----|
| 0 | Missing | blank → `NA` | none |
| 1 | Valid 3-character code; common codes 01–19 → x00 with type | `X20`; `B11` → B00 MS | high |
| 2 | Valid code plus a 4th character → drop the 4th character | `E22I` → E22 | high |
| 3 | 5-character code (`NTEEFINAL`) | `S0341` → S41 PA | high (medium if it falls back to x00) |
| 4 | Legacy 4-character specialty code with same-row `NTEEFINAL` | `B117` + `B1170` → B70 MS | high |
| 5 | EIN crosswalk: reviewed or history-based decision for this org |  | as recorded |
| 6 | Code crosswalk: typos, chapter families, undocumented codes | `052` → O52; `P72` → P70 | high / medium |
| 7 | 4-character specialty code padded and validated, else x00 | `B117` → B70 MS | low |
| 8 | Stub: 2 characters padded and validated; 1 character → x00 | `X2` → X20 | medium / low |
| 9 | Letter O keyed for zero in the digit positions | `O5O` → O50 | medium |
| 10 | Undefined common code → x00, type RG; `Z0x` → Z99 | `B04` → B00 | low |
| 11 | Otherwise unresolved | `G8XZ` → `UNU-Z99-RG` | none |

Input is normalized first: text after the first comma is cut, other
non-alphanumerics are dropped, and case is upper. Placeholder strings
(`INVALID`, `UNDEFINED`, `0`, `000`, …) become missing. The raw input is
always returned unchanged in `ntee_orig`.

### 11.4 Changes from the NCCS and fiscal functions

NCCS’s `transform_ntee_code()` and fiscal’s `get_nteev2()` were run on
more than 6,700 distinct raw codes (`output/nteev2_edge_case_rules.md`).
They agree on valid codes, 4th-character modifiers, common codes,
university and hospital codes, and blanks. Where they differ,
`nteev2_clean()` does this:

| Case | Example | NCCS | fiscal | `nteev2_clean()` |
|----|----|----|----|----|
| 4-character specialty code (~200k rows per file) | `B117` | `EDU-B00-MS` (field lost) | `EDU-B70-MS` (padded, unvalidated) | `NTEEFINAL` first (same row, or other years in the pipeline), then padded **and validated**, then x00. `S034` → S41 from `S0341`, where padding gives S40. |
| Specialty org serving a university or hospital | `B1143` | `EDU-B43-MS` | `UNI-B43-MS` | **UNI / HOS** (fiscal’s reading, by decision). Filter on type `RG` to drop support orgs. |
| 3-character code not in the lookup | `P72`, `X26` | `UNU-Z99-RG` | `HMS-P72-RG` (non-existent code) | Code or EIN crosswalk (`P72` → P70 medium; `X26` → K26 high). Otherwise unresolved. In `ntee_best`, dropped from the history when the org has valid codes. |
| 4-character code whose first 3 aren’t valid | `B71Z`, `T00Z` | `UNU-Z99-RG` | `EDU-B71-RG`; `PSB-TZ0-RG` (malformed) | Crosswalk, EIN crosswalk or letter-O rule, else unresolved. Never emits a code that isn’t in the lookup. |
| 1–2 character stub | `X2`, `B1` | `REL-X20-RG`; `UNU-Z99-RG` | `REL-X2-MT`; `EDU-B1-AA` | Padded and validated (NCCS-like): `X2` → X20, medium. A single letter → x00, low. |
| Punctuation | `E01,` | `HEL-E00-AA` | `HEL-E,0-AA` | Cut at the comma first (NCCS-like). |
| Undefined common code (04, 06–10, 13–18) | `B04` | `UNU-Z99-RG` | `EDU-B00-RG` | x00, type RG, low (fiscal-like). `Z0x` → Z99. |
| 5-character non-specialty code not in the NCCS crosswalk | `B4310` | `UNU-B00-RG` (NCCS bug) | `UNI-B43-RG` | First 3 characters when valid: `UNI-B43-RG`. |
| Type on an invalid code | `Z01` | `UNU-Z99-AA` | `UNU-Z00-AA` | Type `RG`: no type is inferred from a code that doesn’t exist. |
| First character not a letter | `052`, `000` | `UNU-Z99-RG` | `UNU-052-RG` | Code crosswalk only (`052` → O52), else unresolved. `000` is treated as missing. |
| Missing | blank | `UNU-Z99-RG` | `UNU-Z99-RG` | `NA`, so missing stays distinguishable from unresolved. |

Beyond the code itself, `nteev2_clean()` adds:

- **Extra output columns:** `ntee_kind`, `resolution_method` and
  `resolution_confidence` for every row.
- **Two crosswalks:**
  - a code-level one, applied to every org carrying a raw code;
  - an org-level one, the EIN crosswalk of 107,023 decisions from
    history and mission review.

### 11.5 Validation

`scripts/14_test_nteev2_clean.R` runs 22 edge-case tests; all pass.

Wherever the input is a valid code, a common code or a valid code with a
modifier, the converter matches NCCS’s published NTEE-V2 on **100.0%**
of 3,065,169 rows (legacy 2022-08 and IRS 2026-07 files). Every
difference is one of the cases in the table above, by design.

## 12 Review waves W1–W6: how they were run

The remaining orgs that need judgment were sent to LLM review **by
problem, then by EIN**. `scripts/29_review_plan.R` gives every flagged
org a wave, by the problem it has. Each wave is then split into batches
of 400 EINs, in hash order, so every batch is a random draw from its
wave. The briefs and run instructions are in
[`inst/prompts/`](https://github.com/Nonprofit-Open-Data-Collective/nteepatch/blob/main/inst/prompts/README.md).

| Wave | Contents | EINs still to review | With programs |
|:---|:---|---:|---:|
| W4 | No usable text: no mission or programs, or text that W1-W3, W5 and W6 all found uninformative | 308,721 | 153 |

The table counts only EINs **not yet reviewed**. After W1–W6, only W4 is
left.

**The leftovers: W5 and W6.** W1–W3 rated 1,762 orgs `none` because
their text said “N/A”, “none” or “see Schedule O”. Rerunning the same
brief would not help, so two passes used other evidence
(`scripts/33_leftover_waves.R`):

- **W5, Schedule O (402 orgs, brief G).** Schedule O holds the
  statements a filer refers to with “see Schedule O”. It was read from
  the NCCS e-file bucket for these EINs only
  (`output/review_plan/schedule_o_leftovers.csv`). 357 were coded; a
  spot-check found 30 of 30 acceptable.
- **W6, name only (1,360 orgs, brief H).** Many names state the
  activity: a church, a fire department, a booster club. Before running
  it, brief H was tested on 120 labeled pilot orgs with their text
  removed (`scripts/34_name_test.R`). The reviewer declined 26; on the
  other 94, its code was acceptable 74% of the time, against 50% for the
  hybrid rule on the same orgs (83% vs 49% at medium confidence). W6
  coded 465 orgs at medium or low confidence, never high; a spot-check
  found 29 of 30 acceptable.

The 936 orgs neither pass could code keep their rule-based code and join
W4.

**Procedure for each wave:**

1.  **Model.** Sonnet. Haiku was about 7 points worse on the same 800
    orgs, and a Haiku-first cascade would save only about 16% of tokens
    (`output/adjudication/calibration/CALIBRATION_SUMMARY.md`).
2.  **Test batch.** One batch, plus a 30-row spot-check by a separate
    agent, before the wave is launched. The W2 test found 27/30
    acceptable: two misses were trade associations where the reviewer
    put the right code (S41) in `none_fit_alternative` but kept a weaker
    candidate as `best`. W3 found 30/30.
3.  **Fix the brief, then launch.** The brief now says to leave `best`
    empty when a clearly better code exists, and adds the 501(c)(6) →
    S41 note. The batches run 16 at a time; after each group of 15
    batches, a checker re-judges 2 rows per batch.
4.  **Merge** with `27_cat2_review_merge.R`:
    - Codes are validated against the lookup.
    - Two known reviewer errors are fixed: credit unions → W61, and
      501(c)(8) Y42 → Y41.
    - The answer is `none_fit_alternative` whenever it is filled, else
      `best`. A blind arbiter on 60 W1 rows where both were filled
      preferred the alternative 49 times; both were fine 11 times;
      `best` was never better.
5.  **Rebuild** `ntee_best`. Reviewed answers outrank both the rules and
    the earlier mission-only reviews.

| Wave | Rows re-judged | Acceptable | Rate   |
|:-----|---------------:|-----------:|:-------|
| W1   |            236 |        225 | 95.3%  |
| W2   |            324 |        314 | 96.9%  |
| W3   |             48 |         47 | 97.9%  |
| W5   |             30 |         30 | 100.0% |
| W6   |             30 |         29 | 96.7%  |

Spot-check problems are listed in
`output/review_plan/spot_check_problems.csv`. The recurring ones:

- trade associations given an industry code instead of S41;
- church-run services coded X20 instead of the service they provide;
- support organizations coded to philanthropy (T) instead of the field
  they serve.

## 13 Reproducing and versions

The full pipeline is in
[`PIPELINE.md`](https://github.com/Nonprofit-Open-Data-Collective/nteepatch/blob/main/PIPELINE.md),
stage by stage: sources, database, audit, EIN profile, routing,
crosswalks, solution, deliverables. Each stage lists its scripts, inputs
and outputs. `Rscript run_pipeline.R <stage>` runs one stage. The raw
downloads (168 GB) and the DuckDB database (88 GB) are not in the
repository.

**Sources.** `sources/source_manifest.csv` lists every input file with
its URL, size, SHA-256 and update policy:

- **Frozen:** NCCS legacy extracts, never re-downloaded. A changed hash
  is an error.
- **Append-only:** IRS monthly archive, NCCS processed monthly, e-file
  tax years. New vintages are probed and added.
- **Mutable:** IRS `eo1–4`, the NCCS unified BMF, the NTEE-resolved
  crosswalk. Same URL, new content. The hash shows whether it changed.

`scripts/01_fetch_sources.R check` reports what is new or changed
against the manifest. `download` fetches it and logs old and new hashes
in `sources/fetch_log/`.

**Versions.** Three labels tie a result to its inputs:

- **Data vintage** (2026-12): the month of the latest source file.
- **Build version** (v4-2026-12-17): one run of `19_ntee_best.R`. It is
  stored in every row of `ntee_best`.
- **Source manifest hash** (cedd92330863…): a SHA-256 of every input
  file’s hash.

The R package `nteepatch` carries all three in its `DESCRIPTION`;
`nteepatch::nteepatch_version()` returns them. A new data vintage, or a
rule change that alters codes, is a minor version bump.

**LLM steps.** Review is the only step that a rerun can’t reproduce
exactly. The reviewed files are committed
(`output/review_plan/W*/reviewed_*.csv`, `output/adjudication/`,
`output/mission_review/`), so a rebuild reuses them. Only orgs not yet
reviewed go to new waves. The briefs are in `inst/prompts/`.
