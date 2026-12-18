# EIN-level crosswalk: organization (and raw code) to NTEE code

Organization-specific resolutions of ambiguous codes: NTEEFINAL from
another year, the org's history, group siblings, or mission review.
`raw_code = "*"` applies to any ambiguous code of that EIN. Used by
[`nteev2_clean()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteev2_clean.md)
when `ein` is given.

## Usage

``` r
ntee_ein_xwalk
```

## Format

A data frame: `ein2`, `raw_code`, `ntee_code`, `org_type`, `method`,
`evidence`, `confidence`, `reviewed_by`, `review_date`,
`bundle_version`.
