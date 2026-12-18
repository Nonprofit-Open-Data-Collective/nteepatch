# nteepatch 0.1.0

* First release (data vintage 2026-12, build v3-2026-12-17).
* `ntee_best`: one best-guess NTEE code for each of 3,749,614 EINs, with NTEE-V2, org type, method, confidence and category. Includes the W1–W3 mission + programs review waves.
* `ntee_lookup()`, `nteev2_clean()` and helpers; `ein_int()` and `ein_format()`.
* Crosswalks, the subsection rule, `ntee_patch_rules` (evidence for each rule's confidence) and `ntee_labels` (2,367 labeled organizations).
* `nteepatch_version()` ties results to the data vintage, build and source manifest.
* Previously developed as `nteefix` in the `ntee_fix` repository.
