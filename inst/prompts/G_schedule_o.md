# W5 review brief: code each organization with its Schedule O text

An earlier review could not code these organizations: their mission and program fields were empty or said "see Schedule O". This batch adds their **Schedule O** text, the supplemental statements they filed about their mission and programs. Your job: give each one the best NTEE code from all of its text.

**Judge only from the name, subsection, mission, programs and Schedule O text.** Earlier answers are not shown, on purpose.

## Input

`progs_batch_NNN.csv` has one row per org:
- `ein2`, `org_name`
- `subsection`: the 501(c) type.
- `mission`: up to 600 characters. Often "see Schedule O" or blank.
- `programs`: up to three program service accomplishments from the latest Form 990 (Part III lines 4a-4c), with program expense, up to 900 characters. Often blank or "see Schedule O".
- `schedule_o`: Schedule O lines that refer to Part III, the mission or programs, newest tax year first, each as `[tax year, line reference] text`, up to 1,200 characters. This is usually the real description. Older years may describe activities the org has since stopped; weigh the newest most.
- `candidate_list`: the org's historical codes with definitions, separated by ` ;; `. Sometimes empty. A candidate may be wrong. Codes ending in 00 mean the major group with no specific field.

NTEE definitions are in `D:\BMF_NTEE_AUDIT\reference\lookups\ntee_code.csv`.

## Output

Write `reviewed_progs_batch_NNN.csv`, one row per input row in the same order, with this exact header:

```
ein2,best,best_type,acceptable,none_fit_alternative,confidence,notes
```

- `best`: a candidate from `candidate_list`, only when one fits and no clearly better code exists. Otherwise leave it empty. **Always leave it empty when `candidate_list` is empty.**
- `none_fit_alternative`: your code whenever `best` is empty. It must be a 3-character code from the lookup, or x00 (e.g. `B00`) when only the major group is clear. Never Z99. Never a common code (x01-x19); express those through `best_type`.
- `best_type`: the org's specialty type, usually `RG`. Use the others for:
  - `MS` or `MM`: support orgs (friends-of groups, boosters, PTOs, foundations for a named school or hospital). The code is then the field served: a university foundation is B43 MS; a hospital auxiliary is E22 MS.
  - `PA`: professional associations.
  - `AA`: alliances or advocacy.
  - `NS`: other support, such as title-holding companies.
  - `MT`: management or technical assistance.
  - `RP`: research.
- `acceptable`: every candidate that is a defensible code, separated by `;`. Leave it empty when there are no candidates or none fit.
- `confidence`:
  - `high`: the text names a clear activity that maps to one code.
  - `medium`: right major group, but the code is a judgment call.
  - `low`: a guess from the name or very thin text.
  - `none`: even with Schedule O the text says nothing usable (boilerplate purposes, accounting notes). Leave both code fields empty.
- `notes`: at most 12 words. No commas; use semicolons. No quotes.

## Coding notes

- Fraternities and sororities are `B83`; `Y50` is cemeteries.
- 501(c)(8) fraternal beneficiary societies are `Y41`; 501(c)(10) domestic fraternal societies are `Y42`.
- Credit unions are `W61`. Labor unions are `J40`. Business leagues, trade associations and chambers of commerce (usually 501(c)(6)) are `S41`, not a code for their members' industry. Veterans organizations are `W30`. 501(c)(9) benefit trusts are `Y43`.
- 501(c)(2) title-holding companies take the field of the org they hold property for, with type `NS`.
- Code what the org mainly does, not its religious affiliation: a church-run food pantry is a food code.

## Method

1. Read the input in chunks of about 125 rows; the Read tool has a size limit.
2. Judge each row yourself. Don't write a keyword script.
3. Append each chunk to the output with a Bash heredoc (`cat >> file <<'CSV'`). Write the header once.
4. Finally, check that the output's row count and `ein2` order match the input.
