# Get started with nteepatch

`nteepatch` gives every EIN that has appeared in an IRS or NCCS Business
Master File since 1989 one NTEE code, with the method that chose it and
a confidence level. It is a patch: it fills missing codes, repairs
invalid ones and settles conflicts, but it does not check codes that
were already consistent across sources.

``` r
library(nteepatch)
```

## Look up organizations

[`ntee_lookup()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/ntee_lookup.md)
accepts EINs in any common form and returns one row per input, in input
order.

``` r
ntee_lookup(c("EIN-01-0274898", "01-0508136", "10274898", "000000000"))
#>        ein           ein2 best_ntee     nteev2 org_type confidence category
#> 1 10274898 EIN-01-0274898       P82 HMS-P82-RG       RG       high        1
#> 2 10508136 EIN-01-0508136       N00 HMS-N00-MS       MS     medium        2
#> 3 10274898 EIN-01-0274898       P82 HMS-P82-RG       RG       high        1
#> 4        0 EIN-00-0000000      <NA>       <NA>     <NA>       <NA>       NA
#>                                         method
#> 1 mission + programs review, conflicting codes
#> 2 mission + programs review, conflicting codes
#> 3 mission + programs review, conflicting codes
#> 4                                         <NA>
```

EINs never seen in a BMF file come back as `NA`. To withhold codes you
don’t trust, set `min_confidence`. The method and confidence stay, so
you can see what was withheld.

``` r
ntee_lookup(c("01-0274898", "01-0508136"), min_confidence = "high")
#>        ein           ein2 best_ntee     nteev2 org_type confidence category
#> 1 10274898 EIN-01-0274898       P82 HMS-P82-RG       RG       high        1
#> 2 10508136 EIN-01-0508136      <NA>       <NA>       MS     medium        2
#>                                         method
#> 1 mission + programs review, conflicting codes
#> 2 mission + programs review, conflicting codes
```

## How much to trust a code

Each code’s `confidence` comes from the rule that chose it.
`ntee_patch_rules` lists every rule with the evidence behind its
confidence.

``` r
ntee_patch_rules[, c("rule", "confidence", "n_checked", "pct_acceptable")]
#>                                                rule                confidence
#> 1                            single code in history                      high
#> 2                    4th-character modifier dropped                      high
#> 3          invalid code dropped; valid history used                      high
#> 4        specialty code decoded with NTEEFINAL (E1)                      high
#> 5               NTEEFINAL from another vintage (E2)                      high
#> 6  specialty code padded; confirmed by a valid code                      high
#> 7       specialty code padded; no confirmation (E5)                    medium
#> 8      code-level crosswalk: typo or chapter family                      high
#> 9       code-level crosswalk: undocumented IRS code                    medium
#> 10                                      stub padded                      high
#> 11                     undefined common code -> x00                       low
#> 12                                   group siblings                       low
#> 13                 hybrid rule: same-major conflict                      high
#> 14                hybrid rule: cross-major conflict              medium / low
#> 15                                  subsection rule         high (07: medium)
#> 16                    mission review (mission only)      as rated by reviewer
#> 17                        mission + programs review      as rated by reviewer
#> 18                      Schedule O review (wave W5)      as rated by reviewer
#> 19                            name review (wave W6) medium / low (never high)
#>    n_checked pct_acceptable
#> 1         NA             NA
#> 2      84028           97.4
#> 3       6617          100.0
#> 4         25           96.0
#> 5         25           96.0
#> 6       2230          100.0
#> 7         25           88.0
#> 8         NA          100.0
#> 9         NA             NA
#> 10        25           96.0
#> 11        25           28.0
#> 12         5           80.0
#> 13       150           87.0
#> 14      1935           59.8
#> 15       308           94.0
#> 16       800             NA
#> 17       608           96.4
#> 18        30          100.0
#> 19       120           74.0
```

`ntee_best_counts` shows how many EINs each category and confidence
level covers.

``` r
aggregate(n_eins ~ category + confidence, data = ntee_best_counts, FUN = sum)
#>                             category confidence  n_eins
#> 1       1 automatic, high confidence       high 3359121
#> 2     2 automatic temporary, flagged        low   87268
#> 3     2 automatic temporary, flagged     medium  196059
#> 4   3 queue: mission, no usable code       none     252
#> 5 4 flag: no usable code, no mission       none  106914
```

Category 1 is mostly organizations whose codes agree across sources.
Those codes were not reviewed against mission text, so “high” means
consistent, not verified.

## Work with the full table

`ntee_best` holds every EIN. Join it to your own data on the integer
EIN.

``` r
my_orgs <- data.frame(ein = c("01-0274898", "01-0508136"), revenue = c(1.2e6, 3.4e5))
my_orgs$ein_int <- ein_int(my_orgs$ein)
merge(my_orgs, ntee_best, by.x = "ein_int", by.y = "ein", all.x = TRUE)
#>    ein_int        ein revenue best_ntee     nteev2 org_type confidence category
#> 1 10274898 01-0274898 1200000       P82 HMS-P82-RG       RG       high        1
#> 2 10508136 01-0508136  340000       N00 HMS-N00-MS       MS     medium        2
#>                                         method
#> 1 mission + programs review, conflicting codes
#> 2 mission + programs review, conflicting codes
```

## Convert raw codes to NTEE-V2

[`nteev2_clean()`](https://nonprofit-open-data-collective.github.io/nteepatch/reference/nteev2_clean.md)
converts raw codes one observation at a time. Tell it where the codes
came from, because the same string means different things in legacy NCCS
files and in the IRS BMF.

``` r
nteev2_clean(c("B20", "B11", "B20Z", "B117", "052", "X2", ""), source_type = "irs")
#>   ntee_orig ntee_std ntee_kind ntee_resolved nteev2_org_type nteev2_subsector
#> 1       B20      B20    valid3           B20              RG              EDU
#> 2       B11      B11    valid3           B00              MS              EDU
#> 3      B20Z     B20Z valid3mod           B20              RG              EDU
#> 4      B117     B117     spec4           B70              MS              EDU
#> 5       052      052  nonalpha           O52              RG              HMS
#> 6        X2       X2      stub           X20              RG              REL
#> 7               <NA>   missing          <NA>              RG              UNU
#>       nteev2                            resolution_method resolution_confidence
#> 1 EDU-B20-RG                                   valid code                  high
#> 2 EDU-B00-MS                           common code -> x00                  high
#> 3 EDU-B20-RG                        4th character dropped                  high
#> 4 EDU-B70-MS                             specialty padded                   low
#> 5 HMS-O52-RG code crosswalk: typo: letter O keyed as zero                  high
#> 6 REL-X20-RG               code crosswalk: truncated stub                  high
#> 7       <NA>                                      missing                  none
```

For a final code per organization, use `ntee_best$nteev2` instead. It is
built from the chosen code and does not depend on these conversion
rules.

## Score your own rule

`ntee_labels` holds 2,367 organizations whose code was judged against
mission (and often program) text. Use it to test a coding rule or model
against the same reference used here.

``` r
pilot <- subset(ntee_labels, label_set == "conflict pilot 2026-12")
table(hybrid_rule_acceptable = pilot$rule_acceptable, useNA = "ifany")
#> hybrid_rule_acceptable
#> FALSE  TRUE  <NA> 
#>   751  1201    48
```

The labels come from LLM review with arbiter adjudication, not from
human coders. Treat them as a strong reference rather than certainty.

## Versions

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
```

`data_vintage` is the month of the latest source file, `build_version`
is the pipeline run that produced `ntee_best`, and `source_manifest` is
the hash of the list of every input file. Cite all three with your
results.
