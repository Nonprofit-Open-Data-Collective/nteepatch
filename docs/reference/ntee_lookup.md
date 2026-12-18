# Look up the best NTEE code for organizations

Returns one row per input EIN (in input order) from
[ntee_best](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_best.md):
the chosen 3-character code, NTEE-V2, org type, how it was decided, its
confidence and its category. EINs never seen in any BMF file return
`NA`s.

## Usage

``` r
ntee_lookup(ein, min_confidence = NULL)
```

## Arguments

- ein:

  Vector of EINs in any form accepted by
  [`ein_int()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ein_int.md).

- min_confidence:

  Optional: codes below this confidence (`"high"`, `"medium"`, `"low"`)
  are returned as `NA`, with the method and confidence kept, so you can
  see what was withheld.

## Value

A data frame with `ein`, `ein2`, `best_ntee`, `nteev2`, `org_type`,
`confidence`, `category`, `method`.

## Examples

``` r
ntee_lookup(c("EIN-01-0274898", "01-0508136", "000000000"))
#>        ein           ein2 best_ntee     nteev2 org_type confidence category
#> 1 10274898 EIN-01-0274898       P82 HMS-P82-RG       RG       high        1
#> 2 10508136 EIN-01-0508136       N00 HMS-N00-MS       MS     medium        2
#> 3        0 EIN-00-0000000      <NA>       <NA>     <NA>       <NA>       NA
#>                                         method
#> 1 mission + programs review, conflicting codes
#> 2 mission + programs review, conflicting codes
#> 3                                         <NA>
ntee_lookup("01-0274898", min_confidence = "high")
#>        ein           ein2 best_ntee     nteev2 org_type confidence category
#> 1 10274898 EIN-01-0274898       P82 HMS-P82-RG       RG       high        1
#>                                         method
#> 1 mission + programs review, conflicting codes
```
