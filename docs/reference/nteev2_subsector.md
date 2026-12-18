# NTEE-V2 subsector of a 3-character field code

From the first letter, with `UNI` for B40-B43 and B50 and `HOS` for
E20-E22 and E24.

## Usage

``` r
nteev2_subsector(field)
```

## Arguments

- field:

  Character vector of 3-character field codes.

## Value

Character vector of subsector codes.

## Examples

``` r
nteev2_subsector(c("B43", "B82", "E22", "X20"))
#> [1] "UNI" "EDU" "HOS" "REL"
```
