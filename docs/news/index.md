# Changelog

## nteepatch 0.2.0

- Data build v4-2026-12-17 (data vintage unchanged, 2026-12).
- Finished the 1,762 organizations that review waves W1–W3 could not
  code:
  - W5 re-reviewed 402 with their Schedule O statements; 357 coded.
  - W6 coded 465 of the other 1,360 from the name and subsection alone,
    never at high confidence. A test on 120 labeled organizations found
    name-only codes acceptable 74% of the time, against 50% for the
    hybrid rule.
  - The rest keep their rule-based code.
- `ntee_patch_rules` gains rows for the Schedule O and name reviews;
  [`nteepatch_prompt()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteepatch_prompt.md)
  adds briefs `G_schedule_o` and `H_name_only`.

## nteepatch 0.1.0

- First release (data vintage 2026-12, build v3-2026-12-17).
- `ntee_best`: one best-guess NTEE code for each of 3,749,614 EINs, with
  NTEE-V2, org type, method, confidence and category. Includes the W1–W3
  mission + programs review waves.
- [`ntee_lookup()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_lookup.md),
  [`nteev2_clean()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteev2_clean.md)
  and helpers;
  [`ein_int()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ein_int.md)
  and
  [`ein_format()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ein_format.md).
- Crosswalks, the subsection rule, `ntee_patch_rules` (evidence for each
  rule’s confidence) and `ntee_labels` (2,367 labeled organizations).
- [`nteepatch_version()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteepatch_version.md)
  ties results to the data vintage, build and source manifest.
- Previously developed as `nteefix` in the `ntee_fix` repository.
