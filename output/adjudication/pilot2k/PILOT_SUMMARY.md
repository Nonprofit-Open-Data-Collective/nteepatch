# Category 2 pilot: 2,000 cross-major conflicts reviewed against missions

The sample: 1,000 medium-confidence and 1,000 low-confidence orgs from category 2. All are cross-major conflicts with an e-file mission. Four Claude subagent reviewers saw each org's name, 501(c) subsection, mission and shuffled candidate codes. They did not see years, counts or which code a rule would pick. Scripts: `22_cat2_pilot_input.R`, `23_score_pilot.R`.

- **65 orgs (3%):** the mission was uninformative, so they are excluded from the rates below.
- **Ceiling: 88.2%.** That's how often at least one candidate code is acceptable. For the other 11.8% the right code was never in the org's history (e.g. `Y41` for Elks lodges, `S41` for trade associations, `L21` for HUD apartments).

| Rule | Acceptable | Exact best | Same major |
|---|---|---|---|
| Hybrid (current) | 59.8% | 45.9% | 50.0% |
| Mode | 55.5% | 42.3% | 45.5% |
| Most recent | 57.3% | 41.0% | 45.2% |
| Learned major-pair rule (2-fold CV) | 61.2% | 49.8% | 53.9% |
| **Subsection rule, else hybrid** | **64.8%** | **53.3%** | **57.4%** |

How the rules do by organization type:
- **Non-501(c)(3)s (432 orgs):** the subsection rule lifts acceptable picks from 60% to **82%**. This rule takes the candidate implied by the subsection: 05 → J40 or K, 06 → S41, 07 → N50 or B83, 08 → Y41, 09 → Y43, 10 → Y42, 12 → W80, 13 → Y50, 14 → W61, 19 → W30.
- **501(c)(3)s (1,503 orgs):** no rule beats about 60%, while the ceiling is 88%. Only mission review closes that gap.

Two checks on the reviews:
- **Hybrid failures:** a check of 25 random cases found the reviewer right in nearly all of them. Examples: unions coded C20 or A30 instead of J40, a VEBA coded E00 instead of Y43, a Bible college coded X20 instead of B42, a PTSO coded S40 instead of B94.
- **Earlier blind test:** it put cross-major accuracy at 75–80%, but it had only about 150 cross-major orgs. This larger pilot is the better estimate.

Outputs in this folder:
- `rule_scores.csv` and `rule_scores_subsection.csv`
- `hybrid_failures_by_pair.csv`
- `pilot_scored.csv`
- `reviewed_batch_NN.csv`
