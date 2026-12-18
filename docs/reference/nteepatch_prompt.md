# Path to an LLM adjudication brief shipped with the package

The briefs used to code organizations from mission and program text. See
`README.md` in the same folder for how batches are built, run and
merged.

## Usage

``` r
nteepatch_prompt(name = NULL)
```

## Arguments

- name:

  One of `"README"`, `"A_uncoded_mission_only"`,
  `"B_conflict_mission_only"`, `"C_conflict_mission_programs"`,
  `"D_uncoded_mission_programs"`, `"E_arbiter"`, `"F_spot_check"`,
  `"G_schedule_o"`, `"H_name_only"`. With no argument, lists them.

## Value

A file path, or the available names.

## Examples

``` r
nteepatch_prompt()
#> [1] "A_uncoded_mission_only"      "B_conflict_mission_only"    
#> [3] "C_conflict_mission_programs" "D_uncoded_mission_programs" 
#> [5] "E_arbiter"                   "F_spot_check"               
#> [7] "G_schedule_o"                "H_name_only"                
#> [9] "README"                     
readLines(nteepatch_prompt("C_conflict_mission_programs"), n = 5)
#> [1] "# Pilot review brief: conflicting NTEE codes"                                                                                                                                                                                                                                                                                                                                                                                                               
#> [2] ""                                                                                                                                                                                                                                                                                                                                                                                                                                                           
#> [3] "Over the years, each of these organizations has carried two or more NTEE codes from different major groups. Your job: given its mission statement and program descriptions, decide which candidate codes fit and which fits best. The results measure how often automatic rules pick the right code, so **judge only from the name, subsection, mission and programs**. Don't guess which code is most common or most recent; that isn't shown, on purpose."
#> [4] ""                                                                                                                                                                                                                                                                                                                                                                                                                                                           
#> [5] "## Input"                                                                                                                                                                                                                                                                                                                                                                                                                                                   
```
