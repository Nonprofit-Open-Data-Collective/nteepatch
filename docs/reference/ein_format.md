# Format integer EINs as `EIN-XX-XXXXXXX` (the pipeline's `ein2`)

Format integer EINs as `EIN-XX-XXXXXXX` (the pipeline's `ein2`)

## Usage

``` r
ein_format(ein)
```

## Arguments

- ein:

  Vector of EINs in any form accepted by
  [`ein_int()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ein_int.md).

## Value

Character vector.

## Examples

``` r
ein_format(10274898)
#> [1] "EIN-01-0274898"
```
