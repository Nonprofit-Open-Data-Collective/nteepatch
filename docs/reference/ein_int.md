# Normalize EINs to the 9-digit integer used in [ntee_best](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_best.md)

Accepts `"EIN-12-3456789"`, `"12-3456789"`, `"123456789"` or numbers;
leading zeros may be missing.

## Usage

``` r
ein_int(ein)
```

## Arguments

- ein:

  Vector of EINs.

## Value

Integer vector (`NA` where the input has no digits or more than 9).

## Examples

``` r
ein_int(c("EIN-01-0274898", "01-0274898", "10274898", 10274898))
#> [1] 10274898 10274898 10274898 10274898
```
