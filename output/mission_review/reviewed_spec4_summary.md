# Mission review: unresolved 4-character specialty codes (`kind == "spec4"`)

Input: `review_unresolved.csv`, 938 spec4 rows across 103 raw codes (src x code). Each code is a sample of 10 or fewer orgs (B110 has 19 because irs and legacy are both sampled). Output: `reviewed_spec4.csv`, with one row per input row.

Method: I read the name and mission for every row. I picked the best valid 3-character field code (from `reference/lookups/ntee_code.csv`) in the same major letter where possible. The type comes from digits 2-3 (01 AA, 02 MT, 03 PA, 05 RP, 11 MS, 12 MM, 19 NS; other values RG, used for U04C, W06Z and R13Z). When the mission clearly belongs to another letter, I give that letter's best code and set `major_mismatch = TRUE`. `x00` appears only when neither the mission nor the name was informative.

## Headline numbers

| | rows | share |
|---|---|---|
| Total | 938 | |
| Confidence high / medium / low | 344 / 441 / 153 | 37% / 47% / 16% |
| Major letter mismatch | 178 | 19% |
| Ended at `x00` fallback (nothing usable) | 35 | 3.7% |
| Missing or uninformative mission (blank, "See Schedule O", "NONE") | 124 | 13% |

Most mismatches come from T (25 of 38 T rows), W (21 of 63; W050 is 12 of 15 health-information exchanges and hospital IT networks that belong in E), E (18; E03Z is 10 of 10 clinical-research chapters that belong in H), S (17), B (15), P (15) and Y030 (5 of 6).

## Does one code-level rule work?

Mostly no. Of 103 raw codes, only 3 have a modal proposed code of 80% or more, 11 fall between 60% and 80%, and 89 are below 60%. Within one raw code the orgs spread across 4 to 10 different field codes. For example:

- **B110** (19 rows, MS): university/college foundations go to B42/B43/B50 (8), high-school boosters and prep schools to B25 (5), and the rest to K-12 districts, preschool and housing. No single field, so keep B00-MS.
- **B120** (19 rows, MM): band and athletic boosters go to B25 (4). The remainder is scattered across universities, scholarships, a PTO, alumni, Sierra Leone schools (Q34), surgery (G9B) and agriculture (K20).
- **E110 / E120**: hospital and health-system foundations, E22 or E21 (8 of 10 and 7 of 10). E2x is a plausible field rule, but splitting E21 from E22 still needs the name.
- **X110 / X111 / X120**: church endowments and trusts, X20/X21 (9 of 10, 8 of 10, 7 of 10). A rule of `X1xx -> X20` (Christianity) would be right for about 80%.
- **Q050** (world affairs councils): Q20 for 6 of 10.
- **C010**: environmental advocacy, C99 for 7 of 10.
- **M110**: fire-department support, M24 for 5 of 7.

Codes where one rule does work are all single group-exemption families:

- **E03Z**: all are Association of Clinical Research Professionals chapters. Use H99, or keep E with a PA type.
- **U04C**: all are National Society of Black Engineers chapters. Use U42.
- **V039**: all are National Council for Geocosmic Research (astrology) chapters. Use V99.
- **R13Z**: ACLU affiliate foundations. Use R60 (3 of 5).

These are better handled by matching on name or group exemption than by a code rule.

## Does the 4th character predict anything?

**It does not identify a field.** Under the legacy logic (B117 means "supports B70"), the 4th character should be the first digit of the served field. It matches the proposed field's first digit in 10 of 101 rows where the 4th character is 1-9, which is no better than chance.

- **`0`** (802 rows, 87 codes): padding only, with no signal.
- **`1`** (84 rows; A111, B111, E111, E121, L111, N111, P111, S111, T111, X111): proposed fields are spread across the 2x-9x range. Supporting-org language ("supporting organization", "for the benefit of", trust/FBO/endowment) appears at the same rate as in the matching xx110 codes (66% vs 65% for xx11). So `1` adds nothing beyond the MS type that digits 2-3 already carry. These codes do have more letter mismatches (28 of 84, 33%, vs 17% for `0`), driven by bank-trustee trusts in T111, S111, P111 and A111 that support churches, libraries, arts centers and parks.
- **`9`** (P129, V039): V039 is one astrology org family. P129 is mostly orgs with no mission (4 of 7 went to P00). No meaning.
- **`Z`** (E03Z, R13Z, W06Z) and **`C`** (U04C): these mark families of chapters or affiliates (ACRP, ACLU, NSBE) rather than a field. W06Z is a mix of policy and civic orgs (budget watchdog, citizen-action funds, think tanks, a maternal and child health association). R13Z, W06Z and U04C carry non-common middle digits (13, 06, 04), so they are type RG. U04C looks like a mis-keyed U40 plus a suffix.

**Conclusion:** the 4th character does not predict the field served. Where it is not `0` or `1`, it mostly flags a group-exemption family.

## Is the x00 fallback a sound default?

**Yes, as a code-level default.** It is the only rule consistent with the data, because 89 of 103 codes have no dominant field. It keeps the major letter, which the mission confirms for 81% of rows, and the common-code type, which looked appropriate in the large majority of cases (for example, xx11 rows really were single-org supporters). It also does not invent specificity. Caveats:

1. **It loses information that the mission recovers.** Only 3.7% of rows had nothing usable. For about 96%, a specific field code is available from the name and mission. Use the row-level proposals in `reviewed_spec4.csv` where available, and x00 only as the fallback.
2. **T codes are a weak default.** T010, T110, T111 and T120 rows are mostly trusts and supporting orgs whose real field is the beneficiary: churches (X21), arts centers (A61), cancer centers (G30), parks (N32), senior living (P75) and so on. T00 is "correct" only for the letter. 25 of 38 rows mismatch.
3. **Watch W050, Y030 and E03Z.** W050 is mostly health information exchanges (E60). Y030 is miscellaneous professional and trade groups. E03Z is clinical research (H). Their letters are unreliable.
4. **Group families can take a name-based rule:** ACRP -> H99, NSBE -> U42, NCGR -> V99, ACLU -> R60.

## Per-code distribution

| Raw code | Type | n | Proposed codes (count) | Modal share | Major mismatch | x00 | Code-level rule? |
|---|---|---|---|---|---|---|---|
| A010 | AA | 8 | A26 (3), A20 (2), A23 (1), A40 (1), A65 (1) | 38% | 0 | 0 | No; keep x00 fallback |
| A020 | MT | 6 | A20 (2), A25 (1), A51 (1), A62 (1), A63 (1) | 33% | 0 | 0 | No; keep x00 fallback |
| A030 | PA | 10 | A50 (2), A65 (2), A68 (2), A30 (1), A40 (1), A6A (1), N50 (1) | 20% | 1 | 0 | No; keep x00 fallback |
| A050 | RP | 5 | A20 (1), A23 (1), A30 (1), A54 (1), U40 (1) | 20% | 1 | 0 | No; keep x00 fallback |
| A110 | MS | 10 | A51 (2), A61 (2), A25 (1), A62 (1), A68 (1), A69 (1), A6A (1), A6C (1) | 20% | 0 | 0 | No; keep x00 fallback |
| A111 | MS | 10 | B70 (3), A54 (2), A20 (1), A27 (1), A34 (1), A61 (1), X20 (1) | 30% | 4 | 0 | No; keep x00 fallback |
| A120 | MM | 10 | A26 (4), A40 (2), A51 (2), A34 (1), A50 (1) | 40% | 0 | 0 | No; keep x00 fallback |
| A190 | NS | 10 | A65 (5), A60 (2), A20 (1), A40 (1), A68 (1) | 50% | 0 | 0 | No; keep x00 fallback |
| B010 | AA | 7 | B20 (3), B00 (1), B21 (1), B90 (1), T30 (1) | 43% | 1 | 1 | No; keep x00 fallback |
| B020 | MT | 10 | B50 (2), B00 (1), B20 (1), B21 (1), B29 (1), B40 (1), B43 (1), B60 (1), J22 (1) | 20% | 1 | 1 | No; keep x00 fallback |
| B030 | PA | 10 | B20 (6), B40 (2), B70 (1), G98 (1) | 60% | 1 | 0 | Dominant B20; rule plausible |
| B050 | RP | 10 | E60 (2), B00 (1), B20 (1), B40 (1), B43 (1), B90 (1), Q50 (1), S32 (1), W50 (1) | 20% | 5 | 1 | No; keep x00 fallback |
| B110 | MS | 19 | B25 (5), B42 (4), B43 (3), B20 (2), A6E (1), B21 (1), B50 (1), B80 (1), B82 (1) | 26% | 1 | 0 | No; keep x00 fallback |
| B111 | MS | 10 | B20 (4), B29 (2), B43 (2), B25 (1), B50 (1) | 40% | 0 | 0 | No; keep x00 fallback |
| B120 | MM | 19 | B25 (4), B20 (2), B40 (2), B50 (2), A70 (1), B00 (1), B82 (1), B84 (1), B94 (1), G9B (1), K20 (1), N62 (1), Q34 (1) | 21% | 5 | 1 | No; keep x00 fallback |
| B190 | NS | 10 | B20 (2), B21 (2), B41 (2), A32 (1), B29 (1), B43 (1), B90 (1) | 20% | 1 | 0 | No; keep x00 fallback |
| C010 | AA | 10 | C99 (7), C30 (1), C34 (1), W24 (1) | 70% | 1 | 0 | Dominant C99; rule plausible |
| C020 | MT | 10 | C20 (3), C30 (3), C00 (1), C32 (1), C34 (1), C60 (1) | 30% | 0 | 1 | No; keep x00 fallback |
| C030 | PA | 10 | C30 (5), C20 (1), C34 (1), C99 (1), U50 (1), V23 (1) | 50% | 2 | 0 | No; keep x00 fallback |
| C050 | RP | 10 | C30 (4), C99 (2), C00 (1), C20 (1), C36 (1), D30 (1) | 40% | 1 | 1 | No; keep x00 fallback |
| C110 | MS | 10 | C34 (2), C41 (2), C60 (2), C30 (1), C32 (1), D30 (1), D50 (1) | 20% | 2 | 0 | No; keep x00 fallback |
| C120 | MM | 10 | C99 (3), C30 (2), C60 (2), C35 (1), C41 (1), N32 (1) | 30% | 1 | 0 | No; keep x00 fallback |
| D010 | AA | 9 | D20 (4), C34 (1), D30 (1), D40 (1), D61 (1), R99 (1) | 44% | 2 | 0 | No; keep x00 fallback |
| D110 | MS | 10 | D50 (5), D20 (3), D30 (1), D31 (1) | 50% | 0 | 0 | No; keep x00 fallback |
| D120 | MM | 9 | D20 (5), D00 (1), D30 (1), D33 (1), D50 (1) | 56% | 0 | 1 | No; keep x00 fallback |
| E010 | AA | 9 | E80 (2), B20 (1), E22 (1), E32 (1), E40 (1), E42 (1), E70 (1), E99 (1) | 22% | 1 | 0 | No; keep x00 fallback |
| E020 | MT | 10 | E20 (2), E22 (2), E80 (2), E91 (2), E21 (1), E92 (1) | 20% | 0 | 0 | No; keep x00 fallback |
| E030 | PA | 10 | E99 (3), E22 (2), A33 (1), E20 (1), E6A (1), E80 (1), E90 (1) | 30% | 1 | 0 | No; keep x00 fallback |
| E03Z | PA | 10 | H99 (10) | 100% | 10 | 0 | Yes: H99 |
| E050 | RP | 10 | E80 (3), E22 (2), E21 (1), E24 (1), E30 (1), E70 (1), H98 (1) | 30% | 1 | 0 | No; keep x00 fallback |
| E110 | MS | 10 | E22 (5), E21 (3), E30 (1), E50 (1) | 50% | 0 | 0 | No; keep x00 fallback |
| E111 | MS | 10 | E22 (4), E32 (3), B20 (1), E91 (1), P47 (1) | 40% | 2 | 0 | No; keep x00 fallback |
| E120 | MM | 10 | E21 (6), E20 (1), E30 (1), E80 (1), H30 (1) | 60% | 1 | 0 | Dominant E21; rule plausible |
| E121 | MM | 5 | E21 (2), E91 (2), W22 (1) | 40% | 1 | 0 | No; keep x00 fallback |
| E190 | NS | 10 | E91 (4), E21 (2), E20 (1), E22 (1), E80 (1), G41 (1) | 40% | 1 | 0 | No; keep x00 fallback |
| F010 | AA | 8 | F20 (2), F70 (2), F80 (2), F00 (1), F30 (1) | 25% | 0 | 1 | No; keep x00 fallback |
| F020 | MT | 7 | F30 (2), E50 (1), F21 (1), F32 (1), F33 (1), M20 (1) | 29% | 2 | 0 | No; keep x00 fallback |
| F030 | PA | 10 | F30 (4), F20 (1), F32 (1), F60 (1), F70 (1), F80 (1), U50 (1) | 40% | 1 | 0 | No; keep x00 fallback |
| F050 | RP | 6 | F32 (2), F60 (2), F20 (1), F70 (1) | 33% | 0 | 0 | No; keep x00 fallback |
| F110 | MS | 10 | F32 (4), F30 (3), F20 (1), F22 (1), F40 (1) | 40% | 0 | 0 | No; keep x00 fallback |
| G030 | PA | 10 | G20 (2), G90 (2), G9B (2), G40 (1), G41 (1), G54 (1), P40 (1) | 20% | 1 | 0 | No; keep x00 fallback |
| G110 | MS | 10 | G81 (2), E65 (1), G30 (1), G44 (1), G48 (1), G50 (1), G98 (1), H30 (1), H43 (1) | 20% | 3 | 0 | No; keep x00 fallback |
| G120 | MM | 7 | G00 (2), G20 (1), G32 (1), G41 (1), G70 (1), G81 (1) | 29% | 0 | 2 | No; keep x00 fallback |
| H030 | PA | 9 | H96 (3), H40 (1), H48 (1), H60 (1), H92 (1), S50 (1), U50 (1) | 33% | 2 | 0 | No; keep x00 fallback |
| H050 | RP | 8 | H99 (4), E21 (1), H41 (1), H90 (1), U40 (1) | 50% | 2 | 0 | No; keep x00 fallback |
| H110 | MS | 10 | H20 (2), H41 (2), H92 (2), H00 (1), H48 (1), H51 (1), H98 (1) | 20% | 0 | 1 | No; keep x00 fallback |
| H120 | MM | 10 | H30 (4), H99 (3), H00 (1), H43 (1), H80 (1) | 40% | 0 | 1 | No; keep x00 fallback |
| I030 | PA | 10 | I80 (4), I60 (2), I51 (1), I72 (1), I83 (1), V26 (1) | 40% | 1 | 0 | No; keep x00 fallback |
| I110 | MS | 8 | I50 (2), I72 (2), M60 (2), I60 (1), I83 (1) | 25% | 2 | 0 | No; keep x00 fallback |
| I120 | MM | 5 | I60 (1), I71 (1), I72 (1), I80 (1), M60 (1) | 20% | 1 | 0 | No; keep x00 fallback |
| I190 | NS | 6 | I60 (3), I20 (1), I50 (1), I80 (1) | 50% | 0 | 0 | No; keep x00 fallback |
| J030 | PA | 6 | J22 (2), F60 (1), G40 (1), J99 (1), S40 (1) | 33% | 3 | 0 | No; keep x00 fallback |
| L020 | MT | 10 | L21 (3), L22 (3), C35 (1), L20 (1), L50 (1), S50 (1) | 30% | 2 | 0 | No; keep x00 fallback |
| L110 | MS | 9 | L20 (4), L21 (2), L22 (1), L24 (1), W20 (1) | 44% | 1 | 0 | No; keep x00 fallback |
| L111 | MS | 5 | L22 (2), I72 (1), L00 (1), L21 (1) | 40% | 1 | 1 | No; keep x00 fallback |
| L120 | MM | 10 | L20 (6), G41 (1), L22 (1), P20 (1), T30 (1) | 60% | 3 | 0 | Dominant L20; rule plausible |
| L190 | NS | 8 | L22 (3), L20 (2), L24 (2), L41 (1) | 38% | 0 | 0 | No; keep x00 fallback |
| M030 | PA | 8 | M24 (3), M40 (2), E70 (1), M20 (1), M60 (1) | 38% | 1 | 0 | No; keep x00 fallback |
| M110 | MS | 7 | M24 (5), M60 (2) | 71% | 0 | 0 | Dominant M24; rule plausible |
| N030 | PA | 9 | N60 (4), A23 (1), N63 (1), N68 (1), N69 (1), N99 (1) | 44% | 1 | 0 | No; keep x00 fallback |
| N110 | MS | 10 | N60 (3), N30 (1), N32 (1), N52 (1), N62 (1), N65 (1), N68 (1), N6A (1) | 30% | 0 | 0 | No; keep x00 fallback |
| N111 | MS | 7 | N20 (3), N60 (2), N32 (1), O41 (1) | 43% | 1 | 0 | No; keep x00 fallback |
| N120 | MM | 7 | N20 (1), N30 (1), N32 (1), N60 (1), N65 (1), N71 (1), N80 (1) | 14% | 0 | 0 | No; keep x00 fallback |
| O110 | MS | 10 | O23 (3), O20 (2), O41 (2), O21 (1), O52 (1), P30 (1) | 30% | 1 | 0 | No; keep x00 fallback |
| O120 | MM | 7 | O50 (3), O52 (2), B20 (1), Q30 (1) | 43% | 2 | 0 | No; keep x00 fallback |
| P010 | AA | 10 | P20 (4), P40 (2), R23 (2), I72 (1), P43 (1) | 40% | 3 | 0 | No; keep x00 fallback |
| P020 | MT | 10 | P00 (2), P75 (2), K40 (1), P20 (1), P30 (1), P43 (1), P84 (1), S50 (1) | 20% | 2 | 2 | No; keep x00 fallback |
| P030 | PA | 10 | P82 (3), P20 (2), B50 (1), P33 (1), P80 (1), P87 (1), R30 (1) | 30% | 2 | 0 | No; keep x00 fallback |
| P110 | MS | 10 | P76 (3), P75 (2), F33 (1), P28 (1), P30 (1), P46 (1), P82 (1) | 30% | 1 | 0 | No; keep x00 fallback |
| P111 | MS | 10 | F20 (1), F32 (1), J32 (1), P29 (1), P75 (1), P76 (1), P82 (1), P86 (1), W30 (1), X20 (1) | 10% | 5 | 0 | No; keep x00 fallback |
| P120 | MM | 10 | P20 (2), P82 (2), P30 (1), P33 (1), P70 (1), P75 (1), P76 (1), P80 (1) | 20% | 0 | 0 | No; keep x00 fallback |
| P129 | MM | 7 | P00 (4), M60 (1), P60 (1), P75 (1) | 57% | 1 | 4 | No; keep x00 fallback |
| P190 | NS | 10 | P33 (3), L22 (1), P28 (1), P40 (1), P43 (1), P58 (1), P61 (1), P71 (1) | 30% | 1 | 0 | No; keep x00 fallback |
| Q050 | RP | 10 | Q20 (6), Q50 (2), Q00 (1), V22 (1) | 60% | 1 | 1 | Dominant Q20; rule plausible |
| R010 | AA | 10 | R99 (6), R22 (2), R00 (1), R60 (1) | 60% | 0 | 1 | Dominant R99; rule plausible |
| R13Z | RG | 5 | R60 (3), I50 (1), R23 (1) | 60% | 1 | 0 | Dominant R60; rule plausible |
| S020 | MT | 9 | S20 (2), W70 (2), P20 (1), S30 (1), S31 (1), S40 (1), S50 (1) | 22% | 3 | 0 | No; keep x00 fallback |
| S030 | PA | 6 | S20 (3), S30 (1), S40 (1), S50 (1) | 50% | 0 | 0 | No; keep x00 fallback |
| S050 | RP | 5 | S20 (2), L20 (1), S30 (1), U40 (1) | 40% | 2 | 0 | No; keep x00 fallback |
| S110 | MS | 10 | S20 (2), K20 (1), P82 (1), S00 (1), S30 (1), S80 (1), S81 (1), T31 (1), X21 (1) | 20% | 4 | 1 | No; keep x00 fallback |
| S111 | MS | 7 | W30 (2), A40 (1), I80 (1), S20 (1), S41 (1), T70 (1) | 29% | 5 | 0 | No; keep x00 fallback |
| S120 | MM | 9 | S20 (3), E65 (1), S00 (1), S30 (1), S31 (1), S41 (1), Y40 (1) | 33% | 2 | 1 | No; keep x00 fallback |
| S190 | NS | 5 | S20 (3), F32 (1), S22 (1) | 60% | 1 | 0 | Dominant S20; rule plausible |
| T010 | AA | 8 | T00 (3), B43 (1), P40 (1), P80 (1), S80 (1), X21 (1) | 38% | 5 | 3 | No; keep x00 fallback |
| T110 | MS | 10 | T00 (2), A82 (1), B24 (1), E30 (1), O50 (1), P30 (1), P75 (1), T31 (1), T70 (1) | 20% | 6 | 2 | No; keep x00 fallback |
| T111 | MS | 10 | T00 (2), X21 (2), A50 (1), A61 (1), G30 (1), N32 (1), Q30 (1), T30 (1) | 20% | 7 | 2 | No; keep x00 fallback |
| T120 | MM | 10 | H20 (1), O50 (1), P30 (1), P75 (1), S81 (1), T00 (1), T50 (1), T70 (1), X20 (1), Y41 (1) | 10% | 7 | 1 | No; keep x00 fallback |
| U030 | PA | 20 | U41 (8), U42 (3), U30 (2), U33 (2), U50 (2), U20 (1), U21 (1), U34 (1) | 40% | 0 | 0 | No; keep x00 fallback |
| U04C | RG | 10 | U42 (10) | 100% | 0 | 0 | Yes: U42 |
| U050 | RP | 10 | U20 (3), U99 (2), C99 (1), E80 (1), Q43 (1), S30 (1), U41 (1) | 30% | 4 | 0 | No; keep x00 fallback |
| U120 | MM | 5 | B43 (1), Q36 (1), U20 (1), U21 (1), U33 (1) | 20% | 2 | 0 | No; keep x00 fallback |
| V039 | PA | 10 | V99 (10) | 100% | 0 | 0 | Yes: V99 |
| W010 | AA | 7 | W90 (2), E80 (1), P20 (1), Q35 (1), W20 (1), W24 (1) | 29% | 3 | 0 | No; keep x00 fallback |
| W020 | MT | 7 | W20 (3), W00 (2), B20 (1), W61 (1) | 43% | 1 | 2 | No; keep x00 fallback |
| W050 | RP | 15 | E60 (7), W20 (2), C35 (1), E20 (1), E21 (1), E30 (1), U40 (1), W50 (1) | 47% | 12 | 0 | No; keep x00 fallback |
| W06Z | RG | 10 | W20 (2), W24 (2), C20 (1), E70 (1), V22 (1), V24 (1), W00 (1), W22 (1) | 20% | 4 | 1 | No; keep x00 fallback |
| W110 | MS | 5 | W20 (2), T31 (1), W22 (1), W30 (1) | 40% | 1 | 0 | No; keep x00 fallback |
| W190 | NS | 9 | W20 (4), W22 (4), W30 (1) | 44% | 0 | 0 | No; keep x00 fallback |
| X110 | MS | 10 | X21 (6), X20 (3), P20 (1) | 60% | 1 | 0 | Dominant X21; rule plausible |
| X111 | MS | 10 | X21 (6), X20 (2), S20 (1), Y50 (1) | 60% | 2 | 0 | Dominant X21; rule plausible |
| X120 | MM | 10 | X21 (5), P20 (1), X00 (1), X20 (1), X22 (1), X50 (1) | 50% | 1 | 1 | No; keep x00 fallback |
| X190 | NS | 10 | B40 (4), X20 (3), X21 (2), X22 (1) | 40% | 4 | 0 | No; keep x00 fallback |
| Y030 | PA | 6 | F60 (1), N60 (1), S40 (1), W60 (1), X20 (1), Y20 (1) | 17% | 5 | 0 | No; keep x00 fallback |
