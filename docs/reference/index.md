# Package index

## Look up organizations

One best code per EIN, with its method and confidence.

- [`ntee_lookup()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_lookup.md)
  : Look up the best NTEE code for organizations
- [`ntee_best`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_best.md)
  : Best NTEE code per EIN
- [`ntee_best_counts`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_best_counts.md)
  : Counts of EINs by category, method and confidence in ntee_best

## Convert raw codes to NTEE-V2

Observation-level conversion of legacy NCCS and IRS NTEE codes.

- [`nteev2_clean()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteev2_clean.md)
  : Convert raw NTEE codes to NTEE-V2, with a resolution method and
  confidence
- [`nteev2_subsector()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteev2_subsector.md)
  : NTEE-V2 subsector of a 3-character field code
- [`ntee_standardize()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_standardize.md)
  : Normalize raw NTEE codes
- [`ntee_kind()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_kind.md)
  : Classify the form of a (standardized) NTEE code

## EIN helpers

- [`ein_int()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ein_int.md)
  : Normalize EINs to the 9-digit integer used in ntee_best

- [`ein_format()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ein_format.md)
  :

  Format integer EINs as `EIN-XX-XXXXXXX` (the pipeline's `ein2`)

## Evidence and labeled data

Why each rule gets its confidence, and labeled sets for scoring your own
rules.

- [`ntee_patch_rules`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_patch_rules.md)
  : Evidence behind each fix rule's confidence
- [`ntee_labels`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_labels.md)
  : Labeled review sets ("ground truth")

## Crosswalks and lookups

Reusable fixes and reference tables.

- [`ntee_code_xwalk`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_code_xwalk.md)
  : Code-level crosswalk: raw code to NTEE code
- [`ntee_ein_xwalk`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_ein_xwalk.md)
  : EIN-level crosswalk: organization (and raw code) to NTEE code
- [`ntee_subsection_rule`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_subsection_rule.md)
  : Subsection preference rule
- [`ntee_codes`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_codes.md)
  : Valid NTEE codes (NCCS lookup)
- [`nteev2_subsectors`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteev2_subsectors.md)
  : NTEE-V2 subsectors
- [`ntee_legacy_5char`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_legacy_5char.md)
  : NCCS legacy 5-character crosswalk (vendored)

## Versions and prompts

- [`nteepatch_version()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteepatch_version.md)
  : Data vintage, build and package version
- [`nteepatch_prompt()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteepatch_prompt.md)
  : Path to an LLM adjudication brief shipped with the package
