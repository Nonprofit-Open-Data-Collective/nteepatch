# Subsection preference rule

For a non-501(c)(3) organization with conflicting codes, the candidate
implied by its 501(c) subsection is chosen (lowest `rank` first;
`code_prefix` matches a code or its start). In the 2,000-org pilot the
rule's pick was acceptable in 94 percent of the 308 cases where it
fired.

## Usage

``` r
ntee_subsection_rule
```

## Format

A data frame: `subsection`, `rank`, `code_prefix`, `confidence`.
