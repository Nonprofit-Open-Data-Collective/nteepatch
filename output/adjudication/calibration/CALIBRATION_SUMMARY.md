# Calibration: can Haiku replace Sonnet for the remaining reviews?

**No.** On the same 800 orgs, with the same inputs (mission + programs) and the same brief, Haiku's codes were about **7 percentage points worse** than Sonnet's. The pass threshold was 3 points.

Scripts: `scripts/30_score_calibration.R`. Full tables: `scores.md`.

## Results

| | Haiku (H) | Sonnet (B) |
|---|---|---|
| High / medium / low / none | 340 / 407 / 52 / 1 | 252 / 461 / 84 / 3 |
| No candidate fits (writes in another code) | 9.9% | 17.1% |
| Hybrid rule acceptable, as judged by this arm | 62.8% | 62.6% |
| Subsection rule acceptable | 67.1% | 67.9% |
| Reviewer tokens for 800 orgs | ~423k | ~535k |

- **Agreement:** the two models agree on the code 80.2% of the time, about the same as the two Sonnet runs (81.9%).
- **Rule scores barely change:** judged by Haiku, the rules score almost the same as judged by Sonnet. Haiku could be used to *measure* rules, but not to *code* orgs.
- **Arbiter verdicts:** a blind arbiter saw everything for the 121 disagreements:

  | Haiku better | Sonnet better | Both fine | Neither |
  |---|---|---|---|
  | 23 (19%) | 81 (67%) | 13 (11%) | 4 (3%) |

  Net, Sonnet is right on 58 more orgs out of 800, **7.2 points**.
- **Why Haiku loses: it anchors on the candidate list.** In 75 of its 81 losses, Haiku kept one of the org's historical codes where Sonnet wrote in a better code that wasn't a candidate. Examples:
  - a maternal-health charity abroad coded E70, not Q39;
  - a HUD subsidized-housing corporation coded L99, not L21;
  - a 501(c)(6) business league coded J00, not S41;
  - a church-sponsored clothing and utilities ministry coded X20, not P60.
- **Haiku's high-confidence answers are as good as Sonnet's.** On the 340 rows Haiku rated high, only 10 were disagreements: Haiku won 4, Sonnet 3, and 3 were ties. Its medium and low answers account for nearly all the losses.

## Implication for the review plan

- **Use Sonnet for W1–W3.**
- **A cascade is possible but saves little:** run Haiku on everything, keep its high-confidence answers (about 42%), and send the rest to Sonnet. It loses nothing measurable, but it cuts cost only about 16%, assuming Haiku costs about a third as much per token. The Haiku pass used nearly as many tokens as Sonnet, and the cascade adds a second step to manage.
- **Cost estimate unchanged:** about 64M Sonnet tokens for W1–W3.
