# nteepatch

A patch for missing, invalid and conflicting NTEE codes: one best-guess
code for every EIN in the IRS Business Master File, with the method and
the evidence behind each one.

The IRS and NCCS have published Business Master Files since 1989. Over
that time an organization’s NTEE code can be missing, invalid (`B20Z`,
`B117`, `052`), or different from one year to the next. `nteepatch`
gives each EIN **one** decision: its best code, its NTEE-V2 code, how
the code was chosen and how much to trust it. It also ships the tools
and reference data behind those decisions.

``` r
# install.packages("remotes")
remotes::install_github("Nonprofit-Open-Data-Collective/nteepatch")
library(nteepatch)
```

## What this is not

`nteepatch` is a patch, not a fix. It fills missing codes, repairs
invalid ones and settles conflicts between sources. It does not check
codes that were already consistent and validly formatted. About 3.4
million EINs (90%) are rated high confidence mostly because every source
agrees, not because anyone compared the code with what the organization
does. Consistent is not the same as correct, and there is no estimate
yet of how often a consistent code is wrong. Where rule-based picks were
tested against mission text (organizations with conflicting codes), they
were acceptable only about 60% of the time. A permanent fix needs NTEE
coding that is checked against each organization’s mission and programs
at the source.

## Look up organizations

``` r
ntee_lookup(c("EIN-01-0274898", "01-0508136"))
#>       ein           ein2 best_ntee     nteev2 org_type confidence category                  method
#>  10274898 EIN-01-0274898       P82 HMS-P82-RG       RG     ...

# withhold codes below a confidence level
ntee_lookup("01-0274898", min_confidence = "high")
```

`ntee_best` is the full table: about 3.75 million EINs. Its `confidence`
column grades each code:

| confidence | meaning |
|----|----|
| high | the sources agree (one valid code ever held, or codes that differ only below the major group), a fix validated at ≥ 90% acceptable, or a high-confidence review. Most high codes are consistent, not reviewed. |
| medium | a judgment call: the right field, but the specific code could be argued |
| low | a weak signal: thin text, or a rule that is right only about 60% of the time |
| none | no code can be assigned (no usable code and no mission or program text) |

`ntee_patch_rules` lists each rule with the validation behind its
confidence. `ntee_best_counts` shows how many EINs each rule decided.

## Convert raw codes

[`nteev2_clean()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteev2_clean.md)
converts any raw NTEE column to NTEE-V2, one observation at a time. It
records which rule resolved each code and how confident that rule is. It
handles legacy NCCS `NTEECC` (with the same-row `NTEEFINAL`), legacy
`NTEEFINAL`, and IRS `NTEE_CD` differently, because the same string
means different things in each.

``` r
nteev2_clean(c("B20", "B11", "B20Z", "B117", "052", "X2", ""), source_type = "irs")
nteev2_clean("S034", "legacy_nteecc", companion = "S0341")   # PSB-S41-PA, not S40
```

## Data in the package

| Object | What |
|----|----|
| `ntee_best` | One row per EIN: best code, NTEE-V2, org type, confidence, category, method |
| `ntee_best_counts` | EINs by category, method and confidence |
| `ntee_patch_rules` | Each decision rule, its confidence and the validation behind it |
| `ntee_labels` | Labeled review sets (“ground truth”) for scoring a rule or model: 2,000 conflicted orgs and 367 invalid-code fixes |
| `ntee_code_xwalk` | Raw code → code fixes: typos, chapter families, undocumented IRS codes |
| `ntee_ein_xwalk` | Organization-specific fixes (107k EINs) |
| `ntee_subsection_rule` | 501(c) subsection → preferred code |
| `ntee_codes`, `nteev2_subsectors`, `ntee_legacy_5char` | Lookups |

[`nteepatch_prompt()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteepatch_prompt.md)
lists the LLM briefs used to code organizations from their mission and
program text, and returns the path to each one.

## Versions

``` r
nteepatch_version()
#> $package          "0.2.0"
#> $data_vintage     "2026-12"         month of the latest source file
#> $build_version    "v4-2026-12-17"   the pipeline run that produced ntee_best
#> $source_manifest  "cedd9233..."     SHA-256 of the list of every input file and its hash
```

A new data vintage or a rule change that alters codes is a minor version
bump (0.2.0). A bug-fix release that leaves the data unchanged bumps the
last number (0.1.1).

## How it was built

The pipeline, its sources and the method behind each decision are
documented in the repository:
[PIPELINE.md](https://github.com/Nonprofit-Open-Data-Collective/nteepatch/blob/main/PIPELINE.md),
[DELIVERABLES.md](https://github.com/Nonprofit-Open-Data-Collective/nteepatch/blob/main/DELIVERABLES.md)
and [the workflow
guide](https://nonprofit-open-data-collective.github.io/nteepatch/workflow_guide.html).
