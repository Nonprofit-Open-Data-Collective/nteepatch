# Best NTEE code per EIN

One row per EIN ever seen in an IRS or NCCS Business Master File, 1989
to the data vintage (about 3.75 million). Each organization gets one
decision: its best 3-character NTEE code, the NTEE-V2 code built from
it, how the code was chosen and how much to trust it.

## Usage

``` r
ntee_best
```

## Format

A data frame:

- ein:

  EIN as a 9-digit integer; see
  [`ein_int()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ein_int.md)
  and
  [`ein_format()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ein_format.md).

- best_ntee:

  Best 3-character NTEE code (`NA` when none can be assigned).

- nteev2:

  NTEE-V2 code, `SUBSECTOR-CODE-TYPE`, assembled directly from
  `best_ntee` and `org_type`.

- org_type:

  RG (regular) or a specialty type: AA, MT, PA, RP, MS, MM, NS.

- confidence:

  high, medium, low or none. Most high codes are consistent across
  sources, not reviewed against mission text.

- category:

  1 = automatic, high confidence; 2 = automatic but flagged
  (medium/low); 3 = has a mission but it is too vague to code; 4 = no
  usable code and no text.

- method:

  How the code was chosen (e.g. `single code in history`,
  `subsection rule: ...`, `hybrid rule: ...`,
  `mission + programs review`).

The build version is in `attr(ntee_best, "build_version")`.

## Source

Pipeline in
<https://github.com/Nonprofit-Open-Data-Collective/nteepatch>; see
[`nteepatch_version()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteepatch_version.md).

## Details

Codes are chosen from the organization's full code history. Invalid
codes are resolved with crosswalks, legacy NTEEFINAL and validated
padding. Conflicting codes are settled by the subsection rule, the
hybrid rule, or LLM review of the e-filed mission and Form 990 program
text. See
[ntee_patch_rules](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_patch_rules.md)
for the evidence behind each method's confidence.
