# Labeled review sets ("ground truth")

Organizations whose NTEE code was judged from their own mission
statement (and, for some, Form 990 program descriptions) by a reviewer
that did not see the rule-based answer. Use them to score a coding rule
or model.

## Usage

``` r
ntee_labels
```

## Format

A data frame:

- label_set, task:

  Which review and what was asked.

- ein2, org_name, subsection:

  The organization.

- candidates:

  Codes in its history (conflict pilot).

- rule, rule_code:

  The rule being tested and its answer.

- label_code, label_type, label_confidence:

  The adjudicated answer.

- label_input:

  `mission` or `mission + programs`.

- acceptable_codes:

  All codes the reviewer judged defensible, `;`-separated.

- adjudication:

  `one review`, `two reviews agreed`, `two reviews + arbiter`.

- rule_acceptable:

  Was the rule's answer acceptable?

- labeler, notes:

  Who labeled it, and the reviewer's note.

## Details

- `conflict pilot 2026-12`: 2,000 orgs whose history holds valid codes
  from different major groups. For 800 of them, a second review used
  program text as well, and an arbiter settled disagreements.

- `invalid-code fix spot-check 2026-12`: 367 orgs whose raw code was
  invalid. Each records whether the automatic fix was acceptable.

Labels come from LLM review (Claude Sonnet subagents) with arbiter
adjudication, not from human coders. Treat them as a strong reference
rather than certainty: spot-checks of the same process found 90 to 100
percent of answers acceptable.
