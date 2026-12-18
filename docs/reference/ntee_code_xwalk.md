# Code-level crosswalk: raw code to NTEE code

Fixes that apply to every organization carrying a raw code: typos (`052`
-\> O52, `X26` -\> K26), chapter families (`N5XC` -\> N50, `P2C` -\>
P40) and undocumented IRS codes. Each row is backed by mission review of
the organizations carrying the code.

## Usage

``` r
ntee_code_xwalk
```

## Format

A data frame: `raw_code`, `ntee_code`, `org_type`, `method`, `evidence`,
`confidence`, `reviewed_by`, `review_date`.
