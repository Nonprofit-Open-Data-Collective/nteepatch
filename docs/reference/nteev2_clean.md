# Convert raw NTEE codes to NTEE-V2, with a resolution method and confidence

Works row by row on any raw NTEE column: legacy NCCS `NTEECC`
(optionally with the same-row `NTEEFINAL` as `companion`), legacy
`NTEEFINAL` itself, or IRS `NTEE_CD`. Rules apply in a fixed order and
the first that applies wins: valid code; valid code + 4th character;
5-character code; specialty code with companion `NTEEFINAL`; EIN
crosswalk; code crosswalk; specialty code padded and validated, else
x00; stub padded; letter O read as zero; undefined common code -\> x00;
otherwise unresolved (`UNU-Z99-RG`). Missing input gives `NA`, not
`UNU-Z99-RG`.

## Usage

``` r
nteev2_clean(
  ntee,
  source_type = c("legacy_nteecc", "legacy_nteefinal", "irs"),
  companion = NULL,
  ein = NULL,
  code_xwalk = nteepatch::ntee_code_xwalk,
  ein_xwalk = nteepatch::ntee_ein_xwalk,
  valid = nteepatch::ntee_codes$ntee_code,
  legacy5 = .legacy5()
)
```

## Arguments

- ntee:

  Character vector of raw codes.

- source_type:

  `"legacy_nteecc"`, `"legacy_nteefinal"` or `"irs"`.

- companion:

  Optional same-row legacy `NTEEFINAL` (legacy input only).

- ein:

  Optional EINs, to apply the EIN crosswalk.

- code_xwalk, ein_xwalk:

  Crosswalks; default to the packaged
  [ntee_code_xwalk](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_code_xwalk.md)
  and
  [ntee_ein_xwalk](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_ein_xwalk.md).
  Pass `NULL` to skip one.

- valid, legacy5:

  Lookups; default to packaged data.

## Value

A data frame with one row per input: `ntee_orig`, `ntee_std`,
`ntee_kind`, `ntee_resolved`, `nteev2_org_type`, `nteev2_subsector`,
`nteev2`, `resolution_method`, `resolution_confidence`.

## Details

The source matters: a companion `NTEEFINAL` is used only for legacy
input (IRS files have none, so IRS specialty codes can only be padded or
resolved through the EIN crosswalk). See
[`vignette("nteepatch")`](https://nonprofit-open-data-collective.github.io/nteepatch/articles/nteepatch.md)
and the workflow guide for how this differs from NCCS's
`transform_ntee_code()` and fiscal's `get_nteev2()`.

This converts one observation at a time. For the best code per
organization across all years, use
[`ntee_lookup()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_lookup.md)
/
[ntee_best](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_best.md).

## Examples

``` r
nteev2_clean(c("B20", "B11", "B20Z", "B117", "052", "X2", ""), "irs")
#>   ntee_orig ntee_std ntee_kind ntee_resolved nteev2_org_type nteev2_subsector
#> 1       B20      B20    valid3           B20              RG              EDU
#> 2       B11      B11    valid3           B00              MS              EDU
#> 3      B20Z     B20Z valid3mod           B20              RG              EDU
#> 4      B117     B117     spec4           B70              MS              EDU
#> 5       052      052  nonalpha           O52              RG              HMS
#> 6        X2       X2      stub           X20              RG              REL
#> 7               <NA>   missing          <NA>              RG              UNU
#>       nteev2                            resolution_method resolution_confidence
#> 1 EDU-B20-RG                                   valid code                  high
#> 2 EDU-B00-MS                           common code -> x00                  high
#> 3 EDU-B20-RG                        4th character dropped                  high
#> 4 EDU-B70-MS                             specialty padded                   low
#> 5 HMS-O52-RG code crosswalk: typo: letter O keyed as zero                  high
#> 6 REL-X20-RG               code crosswalk: truncated stub                  high
#> 7       <NA>                                      missing                  none
nteev2_clean("S034", "legacy_nteecc", companion = "S0341")
#>   ntee_orig ntee_std ntee_kind ntee_resolved nteev2_org_type nteev2_subsector
#> 1      S034     S034     spec4           S41              PA              PSB
#>       nteev2   resolution_method resolution_confidence
#> 1 PSB-S41-PA companion NTEEFINAL                  high
```
