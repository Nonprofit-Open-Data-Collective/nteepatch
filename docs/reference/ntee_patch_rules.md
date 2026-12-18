# Evidence behind each fix rule's confidence

One row per decision rule: what it applies to, the confidence it
assigns, and the validation that supports it (how many cases were
checked against mission or program text, and the share judged
acceptable).

## Usage

``` r
ntee_patch_rules
```

## Format

A data frame: `rule`, `applies_to`, `confidence`, `evidence`,
`n_checked`, `pct_acceptable`, `source` (file in the pipeline
repository).
