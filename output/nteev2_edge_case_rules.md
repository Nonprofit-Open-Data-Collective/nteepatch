# NTEE → NTEE-V2 conversion: edge-case rules where NCCS and fiscal differ

Compared on 2026-12-16:

- **NCCS**: `transform_ntee_code()` in `UrbanInstitute/nccs-data-bmf` @ `d85bc47`
  (`R/transform_ntee_code.R`, run with `legacy_mode = TRUE` and the current NCCS lookups
  from `s3://nccsdata/lookups/bmf/latest/`, vintage 2026_12). This is what produces the
  `nteev2` columns that panel990 reads from the unified / processed BMF.
- **fiscal**: `get_nteev2()` in `fiscal/R/panel-nteev2.R`.
- **Spec**: `mission-taxonomies/NTEEV2/README.md`.

Both functions were run on 6,700+ distinct raw codes: every code in 4 published NCCS files
(processed 2026-07, processed legacy 2010-01 and 2022-08, unified BMF), every code in the NCCS
5-char crosswalk, and synthetic edge cases. "Rows" = rows carrying codes of that type across
those 4 files (≈9.1M rows), i.e. an order-of-magnitude guide, not a population count.

Full results: `26_nteev2_edge_cases_all_codes.csv` (every code, both outputs, category, row counts).
Examples: `26_nteev2_edge_cases_examples.csv`. Script: `scripts/06_nteev2_edge_cases.R`.

The "Suggested" column is a proposal for discussion, not a decision.

---

## A. Rules where the two already agree (no action)

| # | Rule | Examples (raw → both) | Rows |
|---|---|---|---|
| A0 | Valid 3-char code is used as-is | `X20` → `REL-X20-RG` | 7.3M |
| A1 | 4-char, valid first 3 + **digit** modifier → first 3 | `B834` → `EDU-B83-RG`, `E220` → `HOS-E22-RG`, `P200` → `HMS-P20-RG`, `A6B0` → `ART-A6B-RG` | 89k |
| A2 | 4-char, valid first 3 + **letter** modifier → first 3 | `X20Z` → `REL-X20-RG`, `B24Z` → `EDU-B24-RG`, `A6BZ` → `ART-A6B-RG` | 167k |
| A3 | 3-char specialty / common code (01, 02, 03, 05, 11, 12, 19) → `x00` + type | `B11` → `EDU-B00-MS` | (in A0) |
| A4 | 5-char code in the NCCS crosswalk, outside university/hospital | `S0241` → `PSB-S41-MT`, `I0360` → `HMS-I60-PA`, `A1240` → `ART-A40-MM` | 6k |
| A5 | 3-char university / hospital → UNI / HOS | `B43` → `UNI-B43-RG`, `E22` → `HOS-E22-RG` | 49k |
| A6 | Blank / NA → unknown | `""` → `UNU-Z99-RG` | 1.27M |
| A7 | Case / whitespace / trailing period normalised | `" b43 "`, `B43.` → `UNI-B43-RG` | — |

Note on A1/A2: what the 4th character *means* (e.g. the `Z` in `X20Z`, the `4` in `B834`) is
not documented in the references we have. Both functions discard it; `bmf_long` keeps it in
`ntee_*_orig`.

---

## B. Rules where they differ

| # | Rule | Example | NCCS | fiscal | Rows | Suggested |
|---|---|---|---|---|---|---|
| **B1** | **4-char specialty code** (digits 2-3 in 01-19) | `B117` | `EDU-B00-MS` | `EDU-B70-MS` | **~200k** (largest) | **fiscal's reading**, refined (see note B1) |
| | | `I036` | `HMS-I00-PA` | `HMS-I60-PA` | | |
| | | `S034` | `PSB-S00-PA` | `PSB-S40-PA` | | true field is `S41` (from `NTEEFINAL S0341`) |
| | | `E112` | `HEL-E00-MS` | `HOS-E20-MS` | | subsector: follow B2 decision |
| **B2** | **5-char specialty pointing at a university / hospital field** | `B1143` | `EDU-B43-MS` | `UNI-B43-MS` | ~600 | **Decide.** Spec says specialty codes are never UNI/HOS → NCCS. NCCS gets there only via a crosswalk that pre-dates UNI/HOS. |
| | | `E1120` | `HEL-E20-MS` | `HOS-E20-MS` | | |
| | | `B0143` | `EDU-B43-AA` | `UNI-B43-AA` | | |
| **B3** | 3-char code **not in the NCCS lookup** | `P72` | `UNU-Z99-RG` | `HMS-P72-RG` | ~2k | **Combination**: subsector from the letter (it is reliable), code = flagged/unknown within group (e.g. `HMS-P99-RG` or `HMS-Z99-RG` + `invalid` flag). NCCS throws away a valid major group; fiscal emits a non-existent code. |
| | | `P2C` | `UNU-Z99-RG` | `HMS-P2C-RG` | | |
| | | `D52` | `UNU-Z99-RG` | `ENV-D52-RG` | | |
| **B4** | 4-char whose **first 3 are not a valid code** | `B71Z` | `UNU-Z99-RG` | `EDU-B71-RG` | ~13k | Same as B3. fiscal can emit garbage here: |
| | | `T00Z` | `UNU-Z99-RG` | `PSB-TZ0-RG` | | ← malformed (letter in digit slot) |
| | | `A7XZ` | `UNU-Z99-RG` | `ART-A7X-RG` | | |
| **B5** | **1–2 character stub** | `X2` | `REL-X20-RG` | `REL-X2-MT` | ~500 | **NCCS** (pad with `0`, then validate). fiscal reads the stub digit as a common code (`2` → MT) and emits a 2-char code. |
| | | `O5` | `HMS-O50-RG` | `HMS-O5-RP` | | |
| | | `B4` | `UNI-B40-RG` | `EDU-B4-RG` | | |
| | | `P0` | `UNU-Z99-RG` | `HMS-P0-RG` | | |
| | | `B1` | `UNU-Z99-RG` | `EDU-B1-AA` | | |
| | | `Z` | `UNU-Z99-RG` | `UNU-Z-RG` | | |
| **B6** | **Punctuation** inside the code | `E01,` | `HEL-E00-AA` | `HEL-E,0-AA` | ~20 | **NCCS-like**: strip at the first comma / non-alphanumeric, then apply the rules. Keep the original. |
| | | `B11,` | `EDU-B00-MS` | `EDU-B,0-MS` | | |
| **B7** | 3-char **undefined common code** (04, 06-10, 13-18) | `B04` | `UNU-Z99-RG` | `EDU-B00-RG` | ~40 | **Combination**: subsector from the letter, code `x00`, type `RG` (fiscal) is defensible; or treat as invalid (B3 rule). Tiny. |
| | | `S10` | `UNU-Z99-RG` | `PSB-S00-RG` | | |
| **B8** | 5-char **non-specialty**, not in crosswalk | `B4310` | `UNU-B00-RG` | `UNI-B43-RG` | 0 in sample | **fiscal**. NCCS output is a bug (see note B8). |
| **B9** | Org type on an **invalid** code | `Z01` | `UNU-Z99-AA` | `UNU-Z00-AA` | ~90 | Neither is clean. Suggest `UNU-Z99-RG` (no type inferred from a code that does not exist). |
| **B10** | **First character not a letter** | `052` | `UNU-Z99-RG` | `UNU-052-RG` | ~60 | **NCCS**. |
| | | `000` | `UNU-Z99-RG` | `UNU-000-RG` | | |

---

## Notes

**B1 — evidence that a 4-char specialty code is a truncated 5-char code.**
In the raw legacy files NCCS stored a 4-char `NTEECC` alongside a 5-char `NTEEFINAL` for the same
organisation. For every 4-char specialty `NTEECC` (71,918 rows in 2015-07; 59,686 in 2022-08),
`NTEEFINAL` begins with the `NTEECC` value:

| NTEECC | NTEEFINAL | Reading |
|---|---|---|
| `B117` | `B1170` | single-org support (11) for libraries (B70) |
| `B112` | `B1120` | single-org support for schools (B20) |
| `I036` | `I0360` | professional society (03) for law enforcement (I60) |
| `S034` | `S0341` | professional association for chambers of commerce (S41) |
| `N113` | `N1132` | single-org support for parks (N32) |

So the 4th digit is the **first digit of the field code**. NCCS (`B00`) discards it; fiscal
(`pad "0"`) recovers it but guesses the last digit (64% of the time the true last digit is `0`).
Suggested combination: (1) if a 5-char companion code exists (legacy `NTEEFINAL`), use it;
(2) otherwise field = letter + 4th digit + `0`; (3) validate the result against the lookup,
falling back to `x00` if the padded code does not exist.
Side note: NCCS's processed-legacy files build NTEE-V2 from `NTEECC` (the 4-char form), not
`NTEEFINAL`, so the field information that *is* in the legacy data is lost in the published `nteev2`.

**B2 — UNI/HOS for specialty codes.** The README says no specialty code falls in UNI/HOS
(a fundraising foundation for a university is "EDU", type MS). NCCS output agrees, but only
because the vendored crosswalk (`ntee_legacy_5char.csv`) never uses UNI/HOS at all — it maps even
plain `B43` to `EDU-B43-RG` (NCCS only applies it to 5-char codes, so 3-char `B43` still gets UNI).
Whatever is chosen should be applied identically to B1 (e.g. `E112` → `E20` → HOS or HEL?).

**B3/B4 — invalid codes.** NCCS validates against its lookup (`ntee_code.csv`, 655 codes,
2025-11-15) and maps anything else to `UNU-Z99`. That discards the major group even when the
letter is clearly right (`B71Z` is an education code). Codes like `P72`, `P2C`, `D52`, `X26` may be
pre-2005 or IRS-local codes — worth checking against older NTEE manuals before calling them invalid.

**B8 — NCCS bug (latent).** In `.apply_legacy_5char_crosswalk()`, 5-char codes not in the
crosswalk are first cleaned to `INVALID` (so subsector → `UNU`), then the code slot is derived
from positions 4-5 and passed through the x00 rule. For non-specialty codes this yields nonsense:
`B4310` → `UNU-B00-RG` (positions 4-5 = `10`, a "common code"). The code comment says the
subsector "already resolve[s] correctly via .first", which is not true because the `INVALID`
branch fires first. Not visible in current published files (processed legacy uses 4-char `NTEECC`),
but would surface if `NTEEFINAL` were used. Worth reporting to the NCCS team.

**Labels.** Type `03` is `PA` in NCCS data/code (Professional Societies & Associations per the NCCS
lookup); the NTEEV2 README uses both `PA` and `PS`; fiscal's roxygen calls it "planning/advocacy".
The README assigns no type to 04, 06-10, 13-18.

---

## Decisions needed

1. **B1** — adopt "4th digit = start of field" (+ `NTEEFINAL` when available)? Affects ~200k rows / file.
2. **B2** — specialty codes for universities/hospitals: EDU/HEL (spec, NCCS) or UNI/HOS (fiscal)?
3. **B3/B4** — invalid codes: keep the major group (subsector from the letter) or collapse to UNU?
4. **B7/B9** — minor: undefined common codes and type on invalid codes.
