# nteefix

Best-guess NTEE codes for every EIN in the IRS Business Master File, with the method and the evidence behind each one.

The IRS and NCCS have published Business Master Files since 1989. Over that time an organization's NTEE code can be missing, invalid (`B20Z`, `B117`, `052`), or different from one year to the next. `nteefix` gives each EIN **one** decision: its best code, its NTEE-V2 code, how the code was chosen and how much to trust it. It also ships the tools and reference data behind those decisions.

```r
# install.packages("remotes")
remotes::install_github("Nonprofit-Open-Data-Collective/ntee_fix", subdir = "nteefix")
library(nteefix)
```

## Look up organizations

```r
ntee_lookup(c("EIN-01-0274898", "01-0508136"))
#>       ein           ein2 best_ntee     nteev2 org_type confidence category                  method
#>  10274898 EIN-01-0274898       P82 HMS-P82-RG       RG     ...

# withhold codes below a confidence level
ntee_lookup("01-0274898", min_confidence = "high")
```

`ntee_best` is the full table: about 3.75 million EINs. Its `confidence` column grades each code:

| confidence | meaning |
|---|---|
| high | one valid code ever held, a fix validated at ≥ 90% acceptable, or a high-confidence review |
| medium | a judgment call: the right field, but the specific code could be argued |
| low | a weak signal: thin text, or a rule that is right only about 60% of the time |
| none | no code can be assigned (no usable code and no mission or program text) |

`ntee_fix_rules` lists each rule with the validation behind its confidence. `ntee_best_counts` shows how many EINs each rule decided.

## Convert raw codes

`nteev2_clean()` converts any raw NTEE column to NTEE-V2, one observation at a time. It records which rule resolved each code and how confident that rule is. It handles legacy NCCS `NTEECC` (with the same-row `NTEEFINAL`), legacy `NTEEFINAL`, and IRS `NTEE_CD` differently, because the same string means different things in each.

```r
nteev2_clean(c("B20", "B11", "B20Z", "B117", "052", "X2", ""), source_type = "irs")
nteev2_clean("S034", "legacy_nteecc", companion = "S0341")   # PSB-S41-PA, not S40
```

## Data in the package

| Object | What |
|---|---|
| `ntee_best` | One row per EIN: best code, NTEE-V2, org type, confidence, category, method |
| `ntee_best_counts` | EINs by category, method and confidence |
| `ntee_fix_rules` | Each decision rule, its confidence and the validation behind it |
| `ntee_labels` | Labeled review sets ("ground truth") for scoring a rule or model: 2,000 conflicted orgs and 367 invalid-code fixes |
| `ntee_code_xwalk` | Raw code → code fixes: typos, chapter families, undocumented IRS codes |
| `ntee_ein_xwalk` | Organization-specific fixes (107k EINs) |
| `ntee_subsection_rule` | 501(c) subsection → preferred code |
| `ntee_codes`, `nteev2_subsectors`, `ntee_legacy_5char` | Lookups |

`nteefix_prompt()` lists the LLM briefs used to code organizations from their mission and program text, and returns the path to each one.

## Versions

```r
nteefix_version()
#> $package          "0.1.0"
#> $data_vintage     "2026-12"         month of the latest source file
#> $build_version    "v3-2026-12-17"   the pipeline run that produced ntee_best
#> $source_manifest  "cedd9233..."     SHA-256 of the list of every input file and its hash
```

A new data vintage or a rule change that alters codes is a minor version bump. A fix that leaves the data unchanged is a patch.

## How it was built

The pipeline, its sources and the method behind each decision are documented in the repository: [PIPELINE.md](../PIPELINE.md), [DELIVERABLES.md](../DELIVERABLES.md) and [the workflow guide](../docs/workflow_guide.qmd).
