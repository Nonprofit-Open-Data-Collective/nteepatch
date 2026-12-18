# Data vintage, build and package version

Ties results to their inputs. `data_vintage` is the month of the latest
source file; `build_version` is the run of the pipeline that produced
[ntee_best](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_best.md);
`source_manifest` is the SHA-256 of the source manifest (every input
file and its hash, see the repository's `sources/source_manifest.csv`).

## Usage

``` r
nteepatch_version()
```

## Value

A named list.

## Examples

``` r
nteepatch_version()
#> $package
#> [1] "0.2.0"
#> 
#> $data_vintage
#> [1] "2026-12"
#> 
#> $build_version
#> [1] "v4-2026-12-17"
#> 
#> $build_version_data
#> [1] "v4-2026-12-17"
#> 
#> $source_manifest
#> [1] "cedd923308638f0b70af36a6dd259168b69fd8fb251f00faf5994f1ecba40cec"
#> 
```
