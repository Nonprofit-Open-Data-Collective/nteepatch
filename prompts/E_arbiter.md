# Arbiter brief: two NTEE answers for the same organization

Two reviewers coded each of these organizations and disagreed. You see everything known about the org: its name, 501(c) subsection, mission statement and the program service accomplishments from its latest Form 990 (Part III lines 4a-4c, with program expense). Decide which answer better describes what the organization mainly does.

## Input

`arbiter_input.csv`, one row per org:
- `ein2`, `org_name`, `subsection`
- `mission`: up to 600 characters.
- `programs`: up to three programs with expense. The largest program usually defines the field.
- `X`, `Y`: the two answers, each an NTEE code with its definition. An answer can also say the reviewer judged the text uninformative. The order is random.

NTEE definitions are in `D:\BMF_NTEE_AUDIT\reference\lookups\ntee_code.csv`.

## Output

Write `arbiter_reviewed.csv`, one row per input row in the same order, with this exact header:

```
ein2,verdict,better_code,notes
```

- `verdict`:
  - `X` or `Y`: that answer is clearly better.
  - `BOTH`: both are defensible codes for this org.
  - `NEITHER`: both are wrong; put the right code in `better_code`.
- `better_code`: a valid 3-character code, only when the verdict is `NEITHER`.
- `notes`: at most 12 words. No commas; use semicolons. No quotes.

An answer of "uninformative" loses to any defensible code, and is right only if the text truly says nothing about what the org does.

## Coding notes

- Fraternities and sororities are `B83`; `Y50` is cemeteries.
- 501(c)(8) fraternal beneficiary societies are `Y41`; 501(c)(10) domestic fraternal societies are `Y42`.
- Credit unions are `W61`. Labor unions are `J40`. Business leagues and chambers of commerce are `S41`. Veterans organizations are `W30`.
- A broader code in the right field is defensible (B00 for a school). A foundation or booster supporting a school or hospital can take the field it serves.

## Method

1. Read the input in chunks of about 100 rows.
2. Judge each row yourself. Don't write a keyword script.
3. Append each chunk to the output with a Bash heredoc (`cat >> file <<'CSV'`). Write the header once.
4. Finally, check that the output's row count and `ein2` order match the input.
