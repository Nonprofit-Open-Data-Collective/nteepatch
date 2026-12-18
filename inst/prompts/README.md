# LLM adjudication prompts

Every LLM step in the pipeline is a **batch review**. A script writes CSV batches of organizations, a reviewer model codes each batch with one of the briefs in this folder, and a merge script checks and applies the answers. The model never sees the rule-based answer it is checking, and never sees which code is most common or most recent. That is what makes the answers usable both as fixes and as test labels.

| Brief | Used for | Input columns | Output columns | Written by / merged by |
|---|---|---|---|---|
| [A_uncoded_mission_only.md](A_uncoded_mission_only.md) | Orgs with no usable code, mission only (category 3, first round) | `ein2, org_name, subsection, state, activity_codes, raw_codes, mission` | `ein2, proposed_code, proposed_type, confidence, notes` | `20_cat3_review_input.R` / `21_cat3_merge.R` |
| [B_conflict_mission_only.md](B_conflict_mission_only.md) | Orgs whose history holds conflicting valid codes: the 2,000-org pilot | `ein2, org_name, subsection, mission, candidate_list` | `ein2, best, best_type, acceptable, none_fit_alternative, confidence, notes` | `22_cat2_pilot_input.R` / `23_score_pilot.R`, `27_cat2_review_merge.R` |
| [C_conflict_mission_programs.md](C_conflict_mission_programs.md) | The same task with Form 990 program text added. **Current brief for waves W1 and W2.** | as B, plus `programs` | as B | `29_review_plan.R W1|W2` / `27_cat2_review_merge.R` |
| [D_uncoded_mission_programs.md](D_uncoded_mission_programs.md) | Orgs with weak or no codes, mission + programs, candidate list often empty. **Current brief for wave W3.** | as C | as B | `29_review_plan.R W3` / `27_cat2_review_merge.R` |
| [G_schedule_o.md](G_schedule_o.md) | Orgs W1–W3 rated uninformative, re-reviewed with their Schedule O statements. **Wave W5.** | as C, plus `schedule_o` | as B | `33_leftover_waves.R` / `27_cat2_review_merge.R` |
| [H_name_only.md](H_name_only.md) | Orgs with no usable text anywhere: code from the name and subsection, never high confidence. **Wave W6.** | as C (text mostly empty) | as B | `33_leftover_waves.R` / `27_cat2_review_merge.R`; tested by `34_name_test.R` |
| [E_arbiter.md](E_arbiter.md) | Two reviewers disagree: pick the better answer | `ein2, org_name, subsection, mission, programs, X, Y` | `ein2, verdict, better_code, notes` | `26_score_programs_test.R`, `30_score_calibration.R` |
| [F_spot_check.md](F_spot_check.md) | Quality check of 30 rows per group of reviewed batches | a reviewed batch and its input | counts + problem rows | workflow script (below) |

## How the work is batched

**By problem, then by EIN.** `29_review_plan.R` assigns every org that still needs judgment to one *wave*, by the problem it has, and only then splits the wave into batches of 400 EINs:

| Wave | Problem | Brief | EINs (2026-12) |
|---|---|---|---|
| W1 | valid codes from different major groups, hybrid rule at low confidence, has mission or program text | C | 47,169 |
| W2 | valid codes from different major groups, hybrid rule at medium confidence, has text | C | 59,136 |
| W3 | everything else flagged that has text: orgs coded from the mission alone, the 290 never coded, same-major conflicts and weaker invalid-code fixes (padding only, medium crosswalk, group siblings) | D | 3,941 |
| W5 | W1–W3 orgs rated uninformative whose Schedule O describes their mission or programs | G | 402 |
| W6 | W1–W3 orgs rated uninformative with no Schedule O description: name only | H | 1,360 |
| W4 | no usable text: no mission or programs, or text W1–W3, W5 and W6 all found uninformative | none: left flagged | 308,721 |

Orgs inside a wave are ordered by `hash(ein2 || 'plan')`, so each batch is a random draw from the wave, and any batch is a fair sample for a test run. Grouping by problem keeps one brief per wave and lets each wave be tested and scored on its own; within a wave the EIN batches are independent and run in parallel.

## What is needed to run a wave

1. The DuckDB database with `ntee_best`, `adj_ein`, `efile_mission` and `efile_programs` (stages B–E in [PIPELINE.md](../PIPELINE.md)).
2. `Rscript scripts/29_review_plan.R W2` writes `output/review_plan/W2/progs_batch_NNN.csv`. Copy the wave's brief to `output/review_plan/W2/REVIEW_BRIEF.md`.
3. A reviewer for each batch. We used Claude Code subagents (Sonnet), 16 in parallel, one per batch, each told:

   > You are reviewing nonprofit NTEE codes. Read the brief at `<wave>/REVIEW_BRIEF.md` and follow it exactly. Input: `<wave>/progs_batch_NNN.csv`. Output: `<wave>/reviewed_progs_batch_NNN.csv`. Judge every row yourself from the text; do not write a keyword or scoring script. Do not read any other reviewed file. When done, verify the output row count and ein2 order match the input.

   Any LLM API works the same way. Send the brief as the system prompt and the batch as the user message (in chunks of about 100 rows), then append the CSV rows returned.
4. A spot check: after each group of about 15 batches, a separate agent re-judges 30 rows with [F_spot_check.md](F_spot_check.md). A group under 90% acceptable is re-run.
5. `Rscript scripts/27_cat2_review_merge.R` validates the answers against the lookup and applies the two known reviewer errors (credit unions → W61, 501(c)(8) Y42 → Y41). The answer is `none_fit_alternative` whenever it is filled, else `best`: when reviewers filled both, a blind arbiter on 60 rows found the alternative better 49 times, both fine 11, and `best` better never (`scripts/31_score_best_vs_alt.R`). Then `Rscript scripts/19_ntee_best.R` rebuilds the product.

Cost: W1 used ~0.23M Sonnet tokens per 400-org batch (118 batches, ~28M tokens) and took about an hour with 16 parallel agents.

## Model choice

The calibration test ([../output/adjudication/calibration/CALIBRATION_SUMMARY.md](../output/adjudication/calibration/CALIBRATION_SUMMARY.md)) ran Haiku on the same 800 orgs as Sonnet. Haiku was 7.2 points worse. In most of its losses it settled for a weak historical candidate where Sonnet wrote in a better code. A Haiku-first cascade would save only ~16% of tokens, so all waves use Sonnet.

## Known reviewer errors, corrected at merge

- Fraternities and sororities: some reviewers used `Y50` (cemeteries). The correct code is `B83`.
- 501(c)(8) fraternal beneficiary societies: `Y41`, not `Y42` (Y42 is 501(c)(10)).
- Credit unions: `W61`, not a Q or other W code.

These rules are now stated in briefs C and D, and the merge script still enforces the last two.
