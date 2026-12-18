# Normalize raw NTEE codes

Cuts text after the first comma, drops other non-alphanumeric characters
and upper-cases. Placeholder strings (`INVALID`, `UNDEFINED`, `NA`, `0`,
`000`, ...) become `NA`.

## Usage

``` r
ntee_standardize(x)
```

## Arguments

- x:

  Character vector of raw codes.

## Value

Character vector.

## Examples

``` r
ntee_standardize(c(" b43 ", "E01,", "INVALID"))
#> [1] "B43" "E01" NA   
```
