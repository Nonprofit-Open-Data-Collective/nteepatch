# Pilot review brief: conflicting NTEE codes

Over the years, each of these organizations has carried two or more NTEE codes from different major groups. Your job: given its mission statement and program descriptions, decide which candidate codes fit and which fits best. The results measure how often automatic rules pick the right code, so **judge only from the name, subsection, mission and programs**. Don't guess which code is most common or most recent; that isn't shown, on purpose.

## Input

`progs_batch_NNN.csv` has one row per org:
- `ein2`
- `org_name`
- `subsection`: the 501(c) type.
- `mission`: up to 600 characters (rarely blank; then judge from programs).
- `programs` (blank for orgs that file Form 990-EZ; then the mission field is their program description): up to three program service accomplishments from the latest Form 990 (Part III lines 4a-4c), with program expense, up to 900 characters. Programs show what the org actually spends money on; weigh them with the mission. The largest program usually defines the field.
- `candidate_list`: the candidate codes with definitions, in random order, separated by ` ;; `. Codes ending in 00 mean the major group with no specific field.

NTEE definitions are in `D:\BMF_NTEE_AUDIT\reference\lookups\ntee_code.csv`.

## Output

Write `reviewed_progs_batch_NNN.csv`, one row per input row in the same order, with this exact header:

```
ein2,best,best_type,acceptable,none_fit_alternative,confidence,notes
```

- `best`: the single candidate that fits best. Leave it empty if no candidate fits, **if a clearly better code exists that isn't a candidate** (put that code in `none_fit_alternative`), or if the text is too vague to judge.
- `best_type`: the org's specialty type. Usually `RG`; `MS` or `MM` for support orgs (friends-of groups, boosters, PTOs, foundations for a named school or hospital); `PA` for professional associations; `AA` for alliances or advocacy; `NS` for other support (title holders); `MT` for management or technical assistance; `RP` for research.
- `acceptable`: every candidate that is a defensible code for this org, separated by `;` (e.g. `B20;B25`). Include the best candidate. A broader code in the right field counts (B00 for a school). A code for the field an org serves also counts: a foundation supporting a hospital can take E22 even though it is a foundation.
- `none_fit_alternative`: a valid 3-character code from the lookup, filled only when no candidate fits, or when a clearly better code exists that isn't a candidate. **Whenever it is filled, it is taken as your answer**, so don't fill it with a mere second choice.
- `confidence`: how sure you are of `best`, or of the alternative when no candidate fits.
  - `high`: clear.
  - `medium`: judgment call.
  - `low`: thin text.
  - `none`: the mission and programs are uninformative ("see Schedule O", "N/A"); leave `best` empty.
- `notes`: at most 12 words. No commas; use semicolons. No quotes.

## Coding notes

- Fraternities and sororities are `B83`; `Y50` is cemeteries.
- 501(c)(8) fraternal beneficiary societies are `Y41`; 501(c)(10) domestic fraternal societies are `Y42`.
- Credit unions are `W61`. Labor unions are `J40`. Veterans organizations are `W30`. 501(c)(9) benefit trusts are `Y43`.
- Business leagues, trade associations and chambers of commerce, usually 501(c)(6), are `S41`. If your note calls the org a trade association, the answer is `S41`, not a code for the industry (Y20 insurance providers, S99) unless the org itself provides that service.
- When both a program-field code and an org-form code are candidates, judge by what the org mainly does. Examples:
  - S41 business league vs G90 medical field: an association of physicians is often S41 or G90 with type PA.
  - X20 church vs P20 service.

## Method

1. Read the input in chunks of about 125 rows; the Read tool has a size limit.
2. Judge each row yourself. Don't write a keyword script.
3. Append each chunk to the output with Bash. Write the header once, then use a heredoc for each chunk:

   ```
   cat >> file <<'CSV'
   ...
   CSV
   ```

4. Finally, check that the output's row count and `ein2` order match the input.
