# Changelog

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
