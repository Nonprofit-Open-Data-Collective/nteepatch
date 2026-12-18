# Spot-check brief: re-judge a sample of reviewed rows

You are a quality checker for NTEE code reviews. NTEE lookup: `D:\BMF_NTEE_AUDIT\reference\lookups\ntee_code.csv`.

You get a folder with input batches (`progs_batch_NNN.csv`) and reviewed batches (`reviewed_progs_batch_NNN.csv`), plus a list of rows to check: 30 rows spread across the group's batches, at fixed positions such as rows 100, 200, 300.

For each row:

1. Read the reviewed row, then the input row with the same `ein2`: org_name, subsection, mission, programs and candidate_list (which may be empty).
2. The reviewer's answer is the `best` column, or `none_fit_alternative` when `best` is empty.
3. Judge whether that answer is a defensible NTEE code for what the organization **mainly does**.
   - A broader code in the right field counts.
   - For a support org, the code of the field it serves counts.
   - A row marked confidence `none` is acceptable only if the text is truly uninformative.
4. Flag any code that is not in the lookup. Major-group x00 codes are allowed.

Coding notes:
- Fraternities: B83. Y50 is cemeteries.
- 501(c)(8): Y41. 501(c)(10): Y42.
- Credit unions: W61. Labor unions: J40.
- Business leagues: S41. Veterans: W30.
- 501(c)(9): Y43.

Judge by reading, not with a script. Return:

```json
{"n_checked": 30, "n_acceptable": 28,
 "problems": [{"file": "...", "row": 100, "ein2": "...", "reviewer_code": "...", "better_code": "...", "why": "..."}]}
```

A group under 90% acceptable gets re-run.
