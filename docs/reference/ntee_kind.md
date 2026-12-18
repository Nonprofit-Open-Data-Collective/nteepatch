# Classify the form of a (standardized) NTEE code

One of `valid3`, `valid3mod` (valid code + a 4th character), `five`
(5-character legacy NTEEFINAL), `spec4` (4-character specialty code),
`undef3`, `invalid3`, `invalid4`, `stub`, `nonalpha`, `missing` or
`other`.

## Usage

``` r
ntee_kind(x, valid = nteepatch::ntee_codes$ntee_code)
```

## Arguments

- x:

  Character vector, output of
  [`ntee_standardize()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_standardize.md).

- valid:

  Valid 3-character codes. Defaults to
  [ntee_codes](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_codes.md).

## Value

Character vector.

## Examples

``` r
ntee_kind(ntee_standardize(c("B20", "B20Z", "B117", "I0360", "X2", "052")))
#> [1] "valid3"    "valid3mod" "spec4"     "five"      "stub"      "nonalpha" 
```
