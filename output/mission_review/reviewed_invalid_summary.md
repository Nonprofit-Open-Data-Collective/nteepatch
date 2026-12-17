# Review of invalid / stub / non-alpha NTEE codes (kind != spec4)

Input: `review_unresolved.csv`, 124 rows (irs 78, legacy 46) across 10 raw codes. Per-row results: `reviewed_invalid.csv`.
Every proposed code is in `reference/lookups/ntee_code.csv`.

The review sample has at most 10 rows per code and source, and only 23 of the 124 rows have a mission. So I also read, without changing anything, every EIN that carries each raw code anywhere in `bmf_long`, with its names, `efile_mission` text, and the codes the other NTEE columns give the same EIN. The "full population" figures below come from that read.

IRS codebook (eo-info, Jan 2026): none of these raw codes is in the IRS list. The IRS P7x sequence is P70, P71, P73, P74, P75, so P72 is a gap. `ntee_code_versions.csv` also has no P72 in any version. The IRS says the 4th character "is not defined here", so the 4th characters F/C/Z in W00F, N5XC and E66Z carry no information we can use.

## Recommended crosswalk

| raw | proposed | type | sample agreement | full-population evidence | recommendation |
|---|---|---|---|---|---|
| 052 | O52 | RG | 10/10 | 14/14 EINs are named "THE OHIO STATE UNIVERSITY", have zero revenue and are c3 subordinates (OSU Extension 4-H clubs). 3,279 other EINs with this name carry O52. Digit 0 keyed for the letter O. | **CODE-LEVEL 052 -> O52** (~100%) |
| X26 | K26 | RG | 10/10 | 20/20 are beekeepers associations in Ohio. X is the wrong major letter. The X20/X21 religion hypothesis is rejected. | **CODE-LEVEL X26 -> K26** (100%) |
| N5XC | N50 | RG | 10/10 | 61 of 62 are doll clubs (UFDC); 1 is the Train Collectors Association, also a hobby club. Legacy NCCS already coded 49 of them N50. | **CODE-LEVEL N5XC -> N50** (100%) |
| P2C | P40 | RG | 20/20 | 265 of 278 are named "MOMS CLUB"; the rest are place-name-only chapters in the same EIN series. Legacy coded them P40 (194) or P20 (89). P40 Family Services fits better than the P20 hypothesis. | **CODE-LEVEL P2C -> P40** (~100% MOMS Club; P40 vs P20 is a judgment call) |
| X2 | X20 | RG | 12/12 are X2x (10 X20, 2 X21) | Of 22 orgs, ~20 are churches or ministries. The exception is "Center for At Risk Youth". | **CODE-LEVEL X2 -> X20** (~90%) |
| W64 | N64 | RG | 10/10 are N6x (8 N64, 2 N60) | All 13 are in IN; about 11 are youth soccer (7 Indiana Youth Soccer Assn EINs plus clubs). The other two are a multi-sport program (N60) and one unclear org. The W60 hypothesis is rejected. | **CODE-LEVEL W64 -> N64** (~85%) |
| E66Z | E03 | PA | 11/11 | 63 of 79 are American Association of Pharmaceutical Scientists EINs (likely chapters). About 6 more are pharmacy associations or foundations; the rest are unrelated (hemophilia, transplant, Meals on Wheels). Other columns give these EINs E03, E60 or B03. | **CODE-LEVEL E66Z -> E03** (~80–85%; medium). The E60 hypothesis is rejected. |
| P72 | P70 | RG | 13/20 P70 (65%); the rest I31 4, J20 2, L41 1 | See the P72 section below: about 90% of the missions describe residential or transitional living. | **CODE-LEVEL P72 -> P70** as the fallback, flagged medium. Override with EIN-level codes where a mission is available. |
| W00F | W03 | PA | 16/16 (all ASPA; the sample is biased) | 32 EINs: about 20 are ASPA or ASPA chapters (W03, ~62%). The rest are policy institutes or citizen-action education funds (W05/W24), plus one university foundation (B11). | **EIN-level only.** ASPA -> W03; the others mostly W05. |
| O5O | O50 (default) | RG | 4/5 O50, but 3 of those are low-confidence defaults | 14 EINs, mixed: CHP Explorer program x4 (other columns give O41; O40 fits better), Girls on the Run (O50), youth football (N65), a CDC (S20), an economic development org, a diecast hobby club, a ministry, a production company. O50 genuinely fits about 3–5 of 14. | **EIN-level only.** O5O is clearly a letter-O typo for O50, but the orgs are miscoded, not just mistyped. |

Not in this input but seen in the database: stub `O5` (9 EINs, all O50 in other columns) -> O50, and stub `B2` (7 schools, B20 in other columns) -> B20. Both look like safe pad-with-0 cases. `B09` has 2 EINs (Citywide College Health Squad): EIN-level only.

## P72: the largest group (515 EINs: 257 irs, 256 legacy)

- **Not a valid code.** P72 is in no NTEE version and the IRS P7x list skips it. Yet the IRS keeps assigning it: many holders have recent EIN prefixes (83-, 84-, 85-, 87-), and it appears in 2023–2026 IRS files. So the IRS appears to use it as an internal, undocumented code, not as a one-off keying error.
- **What the orgs are.** I read all 153 informative P72 missions. They are a very coherent group of half-way, transitional and sober-living houses:
  - recovery / sober-living housing: ~50%
  - homeless / transitional shelter: ~18%
  - other residential or transitional homes (women in crisis, trafficking survivors, youth group homes, DD group homes): ~16%
  - re-entry housing for ex-offenders: ~7%
  - youth or foster residential: ~4%
  - other or unclear (an employment program, a riding center, a trail fund, a car ministry): ~5%
- Names alone (362 EINs have no mission) follow the same pattern: "… House", "… Home", "Sober Living", "Transitional Housing", "Recovery", "Haven". Under 1% mention seniors or elders, so the "P70 family = senior care" reading does not hold. These are short-term supportive residences, not senior housing.
- **The NCCS legacy pipeline already mapped 146 P72 EINs to P70** and 47 to P99. A few EINs also carry F22 (9), L41 (7) or X20 (19) in other columns.
- **Recommendation.** At code level, P72 -> P70 (Residential Care), because about 90% of P72 orgs are some form of supervised alternative living. That agreement holds only at the "residential care" level. On the single best code per org, agreement is about 65% in the reviewed sample: re-entry houses fit I31 better, shelters L41, and some recovery houses could be F20/F22. So use P70 as the fallback and let EIN-level mission review override it. Sober-living homes are not treatment, so I kept them in P70 rather than F22.

## irs vs legacy rows with the same raw code

They are the same kind of orgs; in most cases they are literally the same EINs.
- P72: 257 irs vs 256 legacy EINs, heavily overlapping, all recovery or transitional homes in both sources.
- P2C: MOMS Club in both. Legacy has 38 EINs, irs 26.
- W00F, E66Z, W64, X2: the same ASPA, AAPS, Indiana soccer and church EINs appear in both sources.
- X26, N5XC, 052, O5O are irs-only (2023+). X26 first appears in 2024-04, so it is a new keying error.

No code needs different handling by source.

## Patterns behind the invalid codes

- Letter/digit confusion: 052 -> O52 and O5O -> O50 (O for 0).
- Wrong major letter with correct digits: X26 -> K26 and W64 -> N64.
- An undocumented 4th character on an otherwise valid or near-valid code: N5XC, W00F, E66Z.
- Truncated stubs: X2, O5, B2.
- Group-exemption clusters (ASPA, AAPS, UFDC, MOMS Club, OSU 4-H, Ohio beekeepers) make up most rows for every code except P72 and O5O. One code-level entry therefore fixes dozens of EINs at once.
