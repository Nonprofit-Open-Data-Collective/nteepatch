# W6 review brief: code each organization from its name

An earlier review could not code these organizations. Their mission and program fields say nothing usable ("N/A", "none", "see Schedule O") and they filed no Schedule O description. What is left is the **name**, the 501(c) subsection, whatever thin text exists, and the codes the organization has carried. Your job: decide whether the name says enough to pick a code, and if so, which one.

Many names say nothing ("Bear Home Foundation", "JHRC Inc"). Then answer `none`; the org keeps its rule-based code. Only answer when the name itself names an activity, a beneficiary or an organization form.

**Judge only from the name, subsection, thin text and candidates.** Earlier answers are not shown, on purpose.

## Input

`progs_batch_NNN.csv` has one row per org:
- `ein2`, `org_name`
- `subsection`: the 501(c) type. It is a strong signal: 501(c)(6) is a business league, (c)(7) a social club, (c)(19) a veterans group, (c)(2) a title-holding company, (c)(5) a labor or agricultural group.
- `mission`, `programs`: usually empty or uninformative. Use them if they say anything.
- `candidate_list`: the org's historical codes with definitions, separated by ` ;; `. Sometimes empty. A candidate may be wrong. Codes ending in 00 mean the major group with no specific field.

NTEE definitions are in `D:\BMF_NTEE_AUDIT\reference\lookups\ntee_code.csv`.

## Output

Write `reviewed_progs_batch_NNN.csv`, one row per input row in the same order, with this exact header:

```
ein2,best,best_type,acceptable,none_fit_alternative,confidence,notes
```

- `best`: the candidate the name supports, only when one fits and no clearly better code exists. Otherwise leave it empty. Always leave it empty when `candidate_list` is empty.
- `none_fit_alternative`: your code when `best` is empty and the name clearly points to a field no candidate covers. A 3-character code from the lookup, or x00 when only the major group is clear. Never Z99. Never a common code (x01-x19).
- `best_type`: usually `RG`. `MS`/`MM` for support orgs named for what they support (boosters, PTOs, "Friends of", a foundation for a named school or hospital; the code is the field served), `PA` professional associations, `AA` alliances or advocacy, `NS` title-holding companies, `MT` management or technical assistance, `RP` research.
- `acceptable`: every candidate that is defensible given the name, separated by `;`. Leave it empty when no candidate fits or the name says nothing.
- `confidence`: **never `high`**; a name is not enough for that.
  - `medium`: the name states the activity or form unambiguously (a church, a volunteer fire department, a VFW post, a PTO, a youth soccer league, a chamber of commerce, a credit union).
  - `low`: the name suggests a field but could mislead (a "community development" corporation, a family foundation named for a cause).
  - `none`: the name gives no field (a person's or family's name, initials, a place, "Foundation", "Inc"). Leave both code fields empty.
- `notes`: at most 12 words. No commas; use semicolons. No quotes.

## Coding notes

- A family or personal foundation with no stated field is `none`, even if a candidate is T20 or T22: a name like "Smith Family Foundation" does not show what it funds.
- Fraternities and sororities are `B83`; `Y50` is cemeteries.
- 501(c)(8) fraternal beneficiary societies are `Y41`; 501(c)(10) domestic fraternal societies are `Y42`.
- Credit unions are `W61`. Labor unions are `J40`. Business leagues, trade associations and chambers of commerce (usually 501(c)(6)) are `S41`. Veterans organizations are `W30`. 501(c)(9) benefit trusts are `Y43`.
- 501(c)(2) title-holding companies take the field of the org they hold property for, with type `NS` (a Knights of Columbus building company is `Y42` NS when the council is the owner).
- Churches and ministries are `X20` (or a specific denomination code). A ministerial association is `X20` with type `AA`.

## Method

1. Read the input in chunks of about 125 rows; the Read tool has a size limit.
2. Judge each row yourself. Don't write a keyword script.
3. Append each chunk to the output with a Bash heredoc (`cat >> file <<'CSV'`). Write the header once.
4. Finally, check that the output's row count and `ein2` order match the input.
