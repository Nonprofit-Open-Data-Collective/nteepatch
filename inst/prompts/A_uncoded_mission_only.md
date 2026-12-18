# Category 3 mission review brief

> **Corrections applied at merge** (`scripts/21_cat3_merge.R`): the subsection hints below had three errors that reviewers caught: fraternities and sororities are `B83` (`Y50` is Cemeteries), credit unions are `W61`, and 501(c)(8) fraternal beneficiary societies are `Y41` (`Y42` is 501(c)(10)). Parent Booster USA chapters with no program named were set to `B94` low.

These exempt organizations have no usable NTEE code in any BMF file from 1989 to 2026. Each was either never coded or has only invalid or Z99 codes. Each one has a mission statement or program description from its e-filed 990 or 990-EZ. Assign each organization the best NTEE code from its mission.

## Input

`batch_NN.csv` has one row per organization:
- `ein2`
- `org_name`: the latest BMF name.
- `subsection`: the 501(c) type.
- `state`
- `activity_codes`: old IRS activity codes, mostly 000000000 (none).
- `raw_codes`: any invalid codes seen. Treat these as hints only.
- `mission`: truncated to 600 characters.

Valid NTEE codes and their definitions are in `D:\BMF_NTEE_AUDIT\reference\lookups\ntee_code.csv`.

## Output

Write `reviewed_batch_NN.csv`, one row per input row in the same order, with this exact header:

```
ein2,proposed_code,proposed_type,confidence,notes
```

- `proposed_code`:
  - A 3-character code from the lookup, such as `B82` or `P20`.
  - Use x00 (e.g. `B00`) when only the major group is clear.
  - Leave it empty when the mission says nothing usable ("see Schedule O", "N/A", a bare restatement of the name with no field).
  - Never use Z99. Never use a common code (x01–x19) as the code; express those through the type.
- `proposed_type`: the specialty type of the org, almost always `RG`.
  - `MS` or `MM`: an org whose purpose is to support another single org, or multiple orgs (friends-of groups, booster clubs, PTOs, foundations for a named school or hospital).
  - `PA`: professional society or association.
  - `AA`: alliance or advocacy.
  - `NS`: other support.
  - `MT`: management or technical assistance.
  - `RP`: research.
  - For these, `proposed_code` is the field served. A university foundation is `B43` with type `MS`; a hospital auxiliary is `E22` with type `MS`.
- `confidence`:
  - `high`: the mission names a clear activity that maps to one code.
  - `medium`: right major group, but the code is a judgment call.
  - `low`: a guess from the name or very vague text.
  - `none`: no code.
- `notes`: at most 12 words. No commas; use semicolons. No quotes.

## Subsection hints

Use these unless the mission clearly says otherwise:

| Subsection | Usual code |
|---|---|
| 01 | Corporations organized under an act of Congress, e.g. credit unions: Q or S code |
| 02 | Title-holding corporation: `S00` or the field of its parent, type `NS` |
| 04 | Social welfare: often S, L or W |
| 05 | Labor unions `J40`; agricultural `K`; horticultural |
| 06 | Business leagues and chambers `S41` |
| 07 | Social and recreational clubs `N50` (or N60-N69 for sports, Y50 for fraternity/sorority) |
| 08 | Fraternal beneficiary societies `Y42` |
| 09 | VEBAs `Y43` |
| 10 | Domestic fraternal societies `Y42` |
| 13 | Cemeteries `Y50` |
| 14 | Credit unions `Q00`; check the lookup |
| 19 | Veterans organizations `W30` |
| 25 | Title-holding for multiple parents `S00`, type `NS` |
| 91, 92 | Nonexempt charitable trusts: code from the mission, often `T` |

Check every code against the lookup file, and don't invent codes.

## Method

1. Read the input in chunks of about 200 rows; the Read tool has a size limit.
2. Code each chunk.
3. Append it to the output with Bash. Write the header once, then append each chunk's rows with a heredoc:

   ```
   cat >> file <<'CSV'
   ...
   CSV
   ```

4. When done, verify the output's row count equals the input's with `wc -l`. Use the `ein2` from each input row exactly.
