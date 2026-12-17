# Does adding program service accomplishments improve mission review?

**Yes.** On 800 cross-major conflicts, reviewers who also saw the Form 990 program descriptions (Part III lines 4a-4c) were judged right noticeably more often than reviewers who saw only the mission. They also left far fewer orgs uncoded.

All reviewers and the arbiter are Claude subagents (Sonnet reviewers; the arbiter ran on the session's model). None of this is human review yet.

## Design

- **Sample:** 800 of the 2,000 pilot orgs that have program text, 400 medium and 400 low confidence. Program text comes from table `efile_programs` (script 24): the latest tax year with any program description, up to three programs with their expense.
- **Arms**, each a blind review with the same candidate lists and brief:
  - **A:** the original pilot, mission only.
  - **C:** mission only, rerun by new reviewers. This measures run-to-run noise.
  - **B:** mission plus programs, cut to 900 characters.
- **Arbiter:** a separate reviewer saw everything (mission and programs) for the 127 orgs where B and C gave different, not mutually acceptable answers. The two answers were shown in random order with no arm labels.

Scripts: `24_efile_programs.R`, `25_programs_test_input.R`, `26_score_programs_test.R`. The full tables are in `scores.md`.

## Results

**Programs change answers beyond noise.** The two mission-only runs (A, C) agree on the code 87.8% of the time. Mission plus programs agrees with either one only about 81% of the time.

| pair | same code | same major | compatible |
|---|---|---|---|
| A vs C (noise) | 87.8 | 92.5 | 91.5 |
| A vs B | 80.5 | 86.8 | 84.4 |
| C vs B | 81.9 | 87.4 | 86.1 |

**The arbiter backs the program-informed answer about four times as often** on the 127 disagreements:

| subset | n | B (programs) better | C (mission only) better | both fine | neither |
|---|---|---|---|---|---|
| all | 127 | 75 (59%) | 19 (15%) | 30 (24%) | 3 (2%) |
| short mission (<100 chars) | 57 | 39 (68%) | 9 (16%) | 8 (14%) | 1 (2%) |
| longer mission | 70 | 36 (51%) | 10 (14%) | 22 (31%) | 2 (3%) |

- **Net gain:** 75 - 19 = 56 more orgs right out of 800, or **about 7 percentage points**.
  - 18 of the 75 wins are orgs whose mission was uninformative ("See Schedule O", "None", boilerplate) while the programs say exactly what they do.
  - Without those, the gain on informative missions is still about 5 points (57 vs 19).
- **Fewer uncoded orgs:** confidence "none" fell from 20 (C) to 3 (B).
- **More write-ins:** "no candidate fits" rose from 13.3% to 17.1%. Programs reveal the actual field, which is often not among the org's historical codes; e.g. a domestic-violence shelter coded P43, not the P20 or J22 candidates.
- **The ceiling rises:** the share of orgs with at least one acceptable historical candidate is 86.8% under C and 91.7% under B.
- **Rule scores shift up slightly** when judged against B: hybrid 58.8 → 62.6, subsection rule 64.9 → 67.9. The ranking of rules is unchanged.

**Hand check:** I read 25 random disagreements. Programs were better in about 16, mission-only in 2-3, and the rest were ties. B's losses are mostly cases where a minor program pulled the code away from the org's form. Examples: an equine veterinarians' association coded G90 rather than D40; a youth-development org coded W24 because of a voter-registration program.

**Caveat:** the arbiter saw the program text, so it shares information with arm B. That is the right standard (the best code given everything known), but it is not independent ground truth.

## Coverage

Program text exists for 488,506 EINs, the full-990 filers. Among `ntee_best` orgs:
- category 2 with a mission: 82,821 of 131,212 (63%);
- category 3 (mission too vague to code): 49 of 290.

The other category 2 orgs file 990-EZ, whose "mission" field already is the program description.

## Recommendation

Include program text in any further mission review: the full category 2 review, and a re-review of the 49 category 3 orgs that have programs. It costs about 40% more reviewer tokens per row (about 265k vs 180k per 400 rows).
