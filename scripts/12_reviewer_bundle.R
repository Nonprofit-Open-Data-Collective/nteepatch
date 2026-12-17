# 12_reviewer_bundle.R
# Reviewer bundle: one row per EIN with an ambiguous NTEE code (rc_cases), flat columns.
# Text cells that can be parsed back into a JSON bundle:
#   ntee_counts   "ver:CODE=n_years[first-last] | ..."           (n_years = org-years with that code)
#   seq_<ver>     "CODE{first-last};;CODE{year}"  (run-length encoded by year)
#   candidates    "basis:CODE[confidence] | ..."                  (every proposed code, in priority order)
# Modes are taken over org-years (one modal code per EIN x source x year), not rows, so the
# 40 monthly IRS files do not outweigh ~annual legacy files.
# Writes DB table ein_bundle and output/reviewer_bundle/*.csv (+ .xlsx review queue).
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output", "reviewer_bundle")
dir.create(OUT, showWarnings = FALSE, recursive = TRUE)
BUNDLE_VERSION <- "v1-2026-12-16"
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
on.exit(dbDisconnect(con, shutdown = TRUE))
dbExecute(con, sprintf("SET temp_directory='%s'", file.path(ROOT, "tmp"))); dbExecute(con, "SET memory_limit='24GB'")
x <- function(sql) invisible(dbExecute(con, sql))
q <- function(sql) dbGetQuery(con, sql)

# ---- inputs: review results, code-level rules, confidence tiers --------------------------
mr <- rbind(
  transform(read.csv(file.path(ROOT, "output/mission_review/reviewed_spec4.csv"))[, c("ein2", "proposed_code", "confidence")]),
  transform(read.csv(file.path(ROOT, "output/mission_review/reviewed_invalid.csv"))[, c("ein2", "proposed_code", "confidence")]))
mr <- mr[!duplicated(mr$ein2), ]
dbWriteTable(con, "tmp_mission_review", mr, overwrite = TRUE)
rules <- data.frame(
  raw  = c("052", "X26", "N5XC", "P2C", "X2",  "W64", "E66Z", "O5",  "B2",  "P72"),
  code = c("O52", "K26", "N50",  "P40", "X20", "N64", "E03",  "O50", "B20", "P70"),
  conf = c("high","high","high", "high","high","medium","medium","high","high","medium"),
  note = c("letter O keyed as 0; OSU 4-H", "Ohio beekeepers", "doll collector clubs", "MOMS Clubs",
           "truncated stub", "Indiana youth soccer", "pharmaceutical scientists (PA)", "pad 0", "pad 0",
           "supervised/sober/transitional residences; default only"))
dbWriteTable(con, "xw_code_rules", rules, overwrite = TRUE)
tiers <- read.csv(file.path(ROOT, "output/28_confidence_by_fix.csv"))
dbWriteTable(con, "tmp_tiers", tiers[, c("kind", "m", "confidence")], overwrite = TRUE)

x("CREATE OR REPLACE TABLE ref_ntee_def AS SELECT ntee_code, ntee_code_definition def FROM read_csv('D:/BMF_NTEE_AUDIT/reference/lookups/ntee_code.csv', all_varchar=true)")
x("CREATE OR REPLACE MACRO ntee_def(c) AS (SELECT any_value(def) FROM ref_ntee_def WHERE ntee_code = c)")
# human-readable label: CODE {definition}; specialty codes show {type -> field served}
x("CREATE OR REPLACE MACRO ntee_label(c) AS (CASE
  WHEN c IS NULL THEN NULL
  WHEN length(c) IN (4,5) AND is_spec(c) THEN c || ' {' || coalesce(ntee_def(substr(c,1,3)), '?') || ' -> ' ||
       coalesce(ntee_def(spec_field(c)), ntee_def(substr(c,1,1) || '00'), 'field not in NTEE') || '}'
  WHEN ntee_def(c) IS NOT NULL THEN c || ' {' || ntee_def(c) || '}'
  WHEN length(c) >= 4 AND ntee_def(substr(c,1,3)) IS NOT NULL THEN c || ' {' || ntee_def(substr(c,1,3)) || ' + extra character}'
  ELSE c || ' {not a valid NTEE code}' END)")
x("CREATE OR REPLACE TEMP TABLE be AS SELECT DISTINCT ein2 FROM rc_cases")

# ---- org-year codes by version -------------------------------------------------------------
x("
CREATE OR REPLACE TEMP TABLE oy AS
WITH o AS (SELECT o.* , substr(vintage_ym,1,4)::INT yr FROM rc_obs o JOIN be USING (ein2)),
v AS (
  SELECT ein2, yr, 'irs' ver, code FROM o WHERE src='irs' AND code IS NOT NULL
  UNION ALL SELECT ein2, yr, 'nteecc', code FROM o WHERE src='legacy' AND code IS NOT NULL
  UNION ALL SELECT ein2, yr, 'nteefinal', final FROM o WHERE src='legacy' AND final IS NOT NULL)
SELECT ein2, ver, yr, mode(code) code FROM v GROUP BY ALL")

x("
CREATE OR REPLACE TEMP TABLE b_counts AS
WITH c AS (SELECT ein2, ver, code, count(*) n, min(yr) f, max(yr) l FROM oy GROUP BY ALL),
m AS (SELECT ein2, ver, arg_max(code, n*10000 + l) modal, max(n) n_modal, sum(n) n_tot FROM c GROUP BY ALL)
SELECT c.ein2,
  string_agg(c.ver || ':' || c.code || '=' || c.n || '[' || c.f || '-' || c.l || ']', ' | ' ORDER BY c.ver, c.n DESC, c.code) ntee_counts,
  any_value(mi.modal) FILTER (WHERE mi.ver='irs') modal_irs,
  any_value(mi.n_modal || '/' || mi.n_tot) FILTER (WHERE mi.ver='irs') modal_irs_share,
  any_value(mc.modal) FILTER (WHERE mc.ver='nteecc') modal_nteecc,
  any_value(mc.n_modal || '/' || mc.n_tot) FILTER (WHERE mc.ver='nteecc') modal_nteecc_share,
  any_value(mf.modal) FILTER (WHERE mf.ver='nteefinal') modal_nteefinal,
  any_value(mf.n_modal || '/' || mf.n_tot) FILTER (WHERE mf.ver='nteefinal') modal_nteefinal_share
FROM c LEFT JOIN m mi ON mi.ein2=c.ein2 AND mi.ver='irs'
       LEFT JOIN m mc ON mc.ein2=c.ein2 AND mc.ver='nteecc'
       LEFT JOIN m mf ON mf.ein2=c.ein2 AND mf.ver='nteefinal'
GROUP BY c.ein2")

# most frequent 3-char code across legacy NTEECC + IRS, one per org-year
x("
CREATE OR REPLACE TEMP TABLE b_all AS
WITH y AS (SELECT ein2, yr, mode(substr(code,1,3)) c3 FROM oy WHERE ver IN ('irs','nteecc') AND ntee_kind(code) NOT IN ('missing','stub','nonalpha') GROUP BY ALL)
SELECT ein2, mode(c3) modal_ntee3_all, count(*) n_years_coded FROM y GROUP BY ein2")

x("
CREATE OR REPLACE TEMP TABLE b_lab AS
SELECT ein2, string_agg(ntee_label(code), ' ;; ' ORDER BY f, code) raw_codes_label
FROM (SELECT ein2, code, min(yr) f FROM oy GROUP BY ein2, code) GROUP BY ein2")

# run-length sequences per version + volatility
x("
CREATE OR REPLACE TEMP TABLE b_seq AS
WITH r AS (SELECT *, row_number() OVER (PARTITION BY ein2, ver ORDER BY yr) - row_number() OVER (PARTITION BY ein2, ver, code ORDER BY yr) isl FROM oy),
s AS (SELECT ein2, ver, code, min(yr) f, max(yr) l FROM r GROUP BY ein2, ver, code, isl),
t AS (SELECT ein2, ver, string_agg(code || '{' || f || CASE WHEN l>f THEN '-' || l ELSE '' END || '}', ';;' ORDER BY f) seq,
             count(*) - 1 n_changes, count(DISTINCT code) n_distinct FROM s GROUP BY ein2, ver)
SELECT ein2,
  any_value(seq) FILTER (WHERE ver='nteecc') seq_nteecc,
  any_value(seq) FILTER (WHERE ver='nteefinal') seq_nteefinal,
  any_value(seq) FILTER (WHERE ver='irs') seq_irs,
  sum(n_changes) n_changes_total, max(n_distinct) n_distinct_max
FROM t GROUP BY ein2")

x("
CREATE OR REPLACE TEMP TABLE b_flags AS
SELECT ein2,
  string_agg(DISTINCT kind, ',') flag_kinds,
  string_agg(DISTINCT src || ':' || code_orig, ', ') raw_codes,
  min(first_vintage) first_ambiguous, max(last_vintage) last_ambiguous,
  arg_max(code, last_vintage) latest_ambiguous_code, arg_max(kind, last_vintage) latest_ambiguous_kind,
  arg_max(src, last_vintage) latest_ambiguous_src
FROM rc_cases JOIN be USING (ein2) GROUP BY ein2")
x("CREATE OR REPLACE TEMP TABLE b_first AS
   WITH y AS (SELECT ein2, substr(vintage_ym,1,4)::INT yr, bool_or(code IS NOT NULL) coded,
                     bool_or(kind NOT IN ('valid3','valid3mod','missing')) invalid
              FROM rc_obs JOIN be USING (ein2) GROUP BY ALL),
   u AS (SELECT ein2, yr, yr - row_number() OVER (PARTITION BY ein2 ORDER BY yr) isl FROM y WHERE NOT coded),
   ur AS (SELECT ein2, string_agg(CASE WHEN f=l THEN f::VARCHAR ELSE f || '-' || l END, ';;' ORDER BY f) uncoded_years
          FROM (SELECT ein2, min(yr) f, max(yr) l FROM u GROUP BY ein2, isl) GROUP BY ein2)
   SELECT y.ein2, min(yr) first_observed, max(yr) last_observed, min(yr) FILTER (WHERE coded) first_coded_year,
          count(*) years_observed, count(*) FILTER (WHERE NOT coded) n_years_uncoded, any_value(ur.uncoded_years) uncoded_years,
          min(yr) FILTER (WHERE invalid) first_invalid_year
   FROM y LEFT JOIN ur USING (ein2) GROUP BY y.ein2")

# ---- attributes: latest record anywhere, overridden by the latest IRS file ---------------
x("
CREATE OR REPLACE TEMP TABLE b_attr AS
WITH l AS (
  SELECT ein2, arg_max(org_name, vintage_ym) org_name, arg_max(state, vintage_ym) state,
         arg_max(subsection, vintage_ym) subsection, arg_max(revenue_amt, vintage_ym) revenue_amt,
         arg_max(assets_amt, vintage_ym) assets_amt, arg_max(activity_codes, vintage_ym) FILTER (WHERE activity_codes IS NOT NULL) activity_codes
  FROM bmf_long JOIN be USING (ein2) WHERE family IN ('raw_nccs_legacy','raw_irs_monthly') GROUP BY ein2),
i AS (SELECT ein2(EIN) ein2, NAME, SORT_NAME, STATE, SUBSECTION, FOUNDATION, AFFILIATION, \"GROUP\" grp, RULING,
             ACTIVITY, STATUS, FILING_REQ_CD, REVENUE_AMT, ASSET_AMT, NTEE_CD
      FROM src.raw_irs_monthly_2026_12)
SELECT be.ein2, coalesce(i.NAME, l.org_name) org_name, nullif(trim(i.SORT_NAME),'') sort_name,
  coalesce(i.STATE, l.state) state, coalesce(i.SUBSECTION, l.subsection) subsection, i.FOUNDATION foundation,
  i.AFFILIATION affiliation, CASE WHEN coalesce(TRY_CAST(i.grp AS INT), 0) = 0 THEN NULL ELSE i.grp END irs_group, CASE WHEN TRY_CAST(substr(i.RULING,1,4) AS INT) BETWEEN 1900 AND 2030 THEN substr(i.RULING,1,4) END ruling_year,
  coalesce(nullif(i.ACTIVITY,'000000000'), l.activity_codes) activity_codes, i.STATUS irs_status, i.FILING_REQ_CD filing_req,
  coalesce(TRY_CAST(i.REVENUE_AMT AS BIGINT), TRY_CAST(l.revenue_amt AS BIGINT)) revenue_latest,
  coalesce(TRY_CAST(i.ASSET_AMT AS BIGINT), TRY_CAST(l.assets_amt AS BIGINT)) assets_latest,
  i.ein2 IS NOT NULL in_irs_2026_12, i.NTEE_CD irs_ntee_2026_12
FROM be LEFT JOIN l USING (ein2) LEFT JOIN i USING (ein2)")

# legacy GEN and NTEECONF across all legacy files that carry them
sc <- q("SELECT source_id, column_name, column_name_upper FROM source_columns
         WHERE source_id LIKE 'raw_nccs_legacy%' AND column_name_upper IN ('EIN','GEN','NTEECONF','NTEESRC','RULEDATE')
           AND source_id IN (SELECT source_id FROM sources WHERE duplicate_of IS NULL)")
parts <- c()
for (s in unique(sc$source_id)) {
  cs <- sc[sc$source_id == s, ]; col <- function(u) { n <- cs$column_name[cs$column_name_upper == u]; if (length(n)) sprintf('"%s"', n[1]) else "NULL" }
  parts <- c(parts, sprintf("SELECT ein2(%s) ein2, '%s' vin, %s gen, %s conf, %s nsrc, %s rdate FROM src.\"%s\"",
                            col("EIN"), sub("raw_nccs_legacy_", "", s), col("GEN"), col("NTEECONF"), col("NTEESRC"), col("RULEDATE"), s))
}
x(sprintf("
CREATE OR REPLACE TEMP TABLE b_legacy AS
WITH u AS (%s)
SELECT ein2, arg_max(nullif(nullif(trim(gen),''),'0'), vin) FILTER (WHERE nullif(nullif(trim(gen),''),'0') IS NOT NULL) legacy_gen,
       mode(nullif(trim(conf),'')) nteeconf_modal, string_agg(DISTINCT nullif(trim(conf),''), ',') nteeconf_values,
       mode(nullif(trim(nsrc),'')) nteesrc_modal,
       arg_max(substr(nullif(trim(rdate),''),1,4), vin) FILTER (WHERE TRY_CAST(substr(trim(rdate),1,4) AS INT) BETWEEN 1900 AND 2030) legacy_rule_year
FROM u WHERE ein2 IN (SELECT ein2 FROM be) GROUP BY ein2", paste(parts, collapse = "\nUNION ALL ")))

# group siblings: modal valid code among other members of the same IRS group (latest file)
x("
CREATE OR REPLACE TEMP TABLE b_sib AS
WITH g AS (SELECT ein2(EIN) ein2, \"GROUP\" grp, std_ntee(NTEE_CD) c FROM src.raw_irs_monthly_2026_12 WHERE coalesce(TRY_CAST(\"GROUP\" AS INT), 0) <> 0),
v AS (SELECT grp, substr(c,1,3) c3, count(*) n FROM g WHERE ntee_kind(c) IN ('valid3','valid3mod') GROUP BY ALL),
t AS (SELECT grp, arg_max(c3, n) sib_code, max(n) sib_n_modal, sum(n) sib_n_coded FROM v GROUP BY grp),
sz AS (SELECT grp, count(*) group_size FROM g GROUP BY grp)
SELECT a.ein2, t.sib_code, t.sib_n_modal, t.sib_n_coded, sz.group_size,
       round(t.sib_n_modal / t.sib_n_coded, 2) sib_share
FROM b_attr a JOIN t ON t.grp = a.irs_group JOIN sz ON sz.grp = a.irs_group")

# crosswalk suggestion from the evidence ladder (latest ambiguous case per EIN), with fixes
x("
CREATE OR REPLACE TEMP TABLE b_xw AS
-- non-Z99 history: modal valid 3-char code over org-years, any version
WITH h AS (
  SELECT ein2, arg_max(c3, n) hist_code, max(n) hist_n, sum(n) hist_tot FROM (
    SELECT ein2, substr(code,1,3) c3, count(*) n FROM oy
    WHERE ntee_kind(code) IN ('valid3','valid3mod','five') AND substr(code,1,3) <> 'Z99' AND NOT is_spec(code)
    GROUP BY ALL) GROUP BY ein2),
c AS (SELECT *, row_number() OVER (PARTITION BY ein2 ORDER BY last_vintage DESC, n_vintages DESC) rk FROM rc_cases JOIN be USING (ein2)),
k AS (
  SELECT c.ein2, c.kind, c.res_method,
    CASE WHEN c.kind = 'spec4' THEN substr(c.resolved,1,3) END spec_code,
    nullif(c.e2_final_field, 'Z99') e2, nullif(substr(c.e3_irs_code_mode,1,3), 'Z99') e3, nullif(substr(c.e4_legacy_valid_mode,1,3), 'Z99') e4,
    h.hist_code, h.hist_n, h.hist_tot
  FROM c LEFT JOIN h USING (ein2) WHERE rk = 1),
r AS (
  SELECT *,
    CASE WHEN kind = 'spec4' THEN spec_code ELSE coalesce(e2, e3, e4, hist_code) END xw_code,
    CASE WHEN kind = 'spec4' THEN res_method
         WHEN e2 IS NOT NULL THEN 'E2 NTEEFINAL other vintage'
         WHEN e3 IS NOT NULL THEN 'E3 IRS code same EIN'
         WHEN e4 IS NOT NULL THEN 'E4 valid legacy code same EIN'
         WHEN hist_code IS NOT NULL THEN 'E4 valid legacy code same EIN (non-Z99 history)'
         ELSE 'unresolved' END xw_method
  FROM k)
SELECT r.ein2, CASE WHEN xw_code = 'Z99' THEN NULL ELSE xw_code END xw_code,
  CASE WHEN xw_code IS NULL OR xw_code = 'Z99' THEN 'unresolved' ELSE xw_method END xw_method,
  t.confidence xw_confidence, r.hist_code, r.hist_n || '/' || r.hist_tot hist_share
FROM r LEFT JOIN tmp_tiers t ON t.kind = r.kind AND t.m = substr(r.xw_method,1,2)")
x("
CREATE OR REPLACE TEMP TABLE b_rule AS
SELECT DISTINCT ON (c.ein2) c.ein2, r.raw rule_raw, r.code rule_code, r.conf rule_conf, r.note rule_note
FROM rc_cases c JOIN be USING (ein2) JOIN xw_code_rules r ON r.raw = c.code ORDER BY c.ein2, c.last_vintage DESC")

# ---- assemble ---------------------------------------------------------------------------
x(sprintf("
CREATE OR REPLACE TABLE ein_bundle AS
WITH b AS (
SELECT be.ein2, a.org_name, a.sort_name, a.state, a.subsection, a.foundation, a.affiliation, a.irs_group, lg.legacy_gen,
  rr.ruling_year, rr.ruling_ym_latest, rr.n_distinct_year ruling_n_distinct_years, rr.ruling_seq, a.irs_status, a.filing_req, a.revenue_latest, a.assets_latest, a.in_irs_2026_12,
  bf.first_observed, bf.last_observed, bf.first_coded_year, bf.years_observed, bf.n_years_uncoded, bf.uncoded_years, bf.first_invalid_year,
  TRY_CAST(bf.first_coded_year AS INT) - rr.ruling_year years_ruling_to_code,
  f.flag_kinds, f.raw_codes, lb.raw_codes_label, f.latest_ambiguous_code, f.latest_ambiguous_kind, f.latest_ambiguous_src,
  m.mission_year, m.mission_src, left(regexp_replace(m.mission, '\\s+', ' ', 'g'), 2000) mission,
  ba.modal_ntee3_all, ba.n_years_coded,
  cn.modal_irs, cn.modal_irs_share, cn.modal_nteecc, cn.modal_nteecc_share, cn.modal_nteefinal, cn.modal_nteefinal_share,
  a.irs_ntee_2026_12, lg.nteesrc_modal, lg.nteeconf_modal, lg.nteeconf_values,
  cn.ntee_counts, s.seq_nteecc, s.seq_nteefinal, s.seq_irs, s.n_changes_total, s.n_distinct_max,
  a.activity_codes,
  sb.sib_code, sb.sib_share, sb.sib_n_coded, sb.group_size,
  ru.rule_code, ru.rule_conf, ru.rule_note,
  xw.xw_code, xw.xw_method, xw.xw_confidence, xw.hist_code hist_code_non_z99, xw.hist_share,
  mr.proposed_code mission_review_code, mr.confidence mission_review_conf
FROM be
LEFT JOIN b_attr a USING (ein2) LEFT JOIN b_legacy lg USING (ein2) LEFT JOIN b_first bf USING (ein2)
LEFT JOIN b_flags f USING (ein2) LEFT JOIN efile_mission m USING (ein2) LEFT JOIN b_all ba USING (ein2)
LEFT JOIN b_counts cn USING (ein2) LEFT JOIN b_lab lb USING (ein2) LEFT JOIN b_seq s USING (ein2) LEFT JOIN b_sib sb USING (ein2)
LEFT JOIN b_rule ru USING (ein2) LEFT JOIN ruling_ein rr USING (ein2) LEFT JOIN b_xw xw USING (ein2) LEFT JOIN tmp_mission_review mr USING (ein2)),
d AS (
SELECT *,
  -- fallback: specialty -> letter+00 ; other -> letter+99 ; else Z99
  CASE WHEN regexp_matches(coalesce(latest_ambiguous_code,''), '^[A-Z]')
       THEN substr(latest_ambiguous_code,1,1) || CASE WHEN latest_ambiguous_kind='spec4' THEN '00' ELSE '99' END
       ELSE 'Z99' END fallback_code,
  sib_code IS NOT NULL AND sib_share >= 0.7 AND sib_n_coded >= 5 AS sib_ok
FROM b)
SELECT *,
  CASE WHEN mission_review_conf='high' THEN mission_review_code
       WHEN xw_method LIKE 'E1%%' OR xw_method LIKE 'E2%%' THEN xw_code
       WHEN rule_code IS NOT NULL THEN rule_code
       WHEN mission_review_conf='medium' THEN mission_review_code
       WHEN xw_method LIKE 'E3%%' OR xw_method LIKE 'E4%%' THEN xw_code
       WHEN sib_ok THEN sib_code
       WHEN xw_method LIKE 'E5%%' THEN xw_code
       WHEN mission_review_conf='low' THEN mission_review_code
       ELSE fallback_code END best_guess,
  CASE WHEN mission_review_conf='high' THEN 'mission review'
       WHEN xw_method LIKE 'E1%%' OR xw_method LIKE 'E2%%' THEN 'history: NTEEFINAL'
       WHEN rule_code IS NOT NULL THEN 'code-level crosswalk'
       WHEN mission_review_conf='medium' THEN 'mission review'
       WHEN xw_method LIKE 'E3%%' THEN 'history: IRS code'
       WHEN xw_method LIKE 'E4%%' THEN 'history: legacy code'
       WHEN sib_ok THEN 'group siblings'
       WHEN xw_method LIKE 'E5%%' THEN 'padding'
       WHEN mission_review_conf='low' THEN 'mission review'
       ELSE 'fallback' END best_basis,
  CASE WHEN mission_review_conf IN ('high','medium','low') AND mission_review_conf = 'high' THEN 'high'
       WHEN xw_method LIKE 'E1%%' OR xw_method LIKE 'E2%%' THEN coalesce(xw_confidence, 'high')
       WHEN rule_code IS NOT NULL THEN rule_conf
       WHEN mission_review_conf='medium' THEN 'medium'
       WHEN xw_method LIKE 'E3%%' OR xw_method LIKE 'E4%%' THEN coalesce(xw_confidence, 'medium')
       WHEN sib_ok THEN CASE WHEN sib_share >= 0.9 THEN 'medium' ELSE 'low' END
       WHEN xw_method LIKE 'E5%%' THEN 'low'
       WHEN mission_review_conf='low' THEN 'low'
       ELSE 'none' END best_confidence,
  concat_ws(' | ',
    CASE WHEN mission_review_code IS NOT NULL THEN 'mission_review:' || mission_review_code || '[' || mission_review_conf || ']' END,
    CASE WHEN xw_code IS NOT NULL THEN substr(xw_method,1,2) || ':' || xw_code || '[' || coalesce(xw_confidence,'?') || ']' END,
    CASE WHEN rule_code IS NOT NULL THEN 'code_rule:' || rule_code || '[' || rule_conf || ']' END,
    CASE WHEN sib_code IS NOT NULL THEN 'siblings:' || sib_code || '[' || sib_share || ' of ' || sib_n_coded || ']' END,
    'fallback:' || fallback_code) candidates,
  NULL::VARCHAR review_decision, NULL::VARCHAR review_type, NULL::VARCHAR reviewer, NULL::VARCHAR reviewed_at, NULL::VARCHAR review_notes,
  '%s' bundle_version
FROM d", BUNDLE_VERSION))

# ---- completed reviews: fill review_* and let a high/medium review decide best_guess ----------
rv_files <- list.files(file.path(ROOT, "output/mission_review"), pattern = "^core_reviewed\\.csv$", recursive = TRUE, full.names = TRUE)
if (length(rv_files)) {
  rv <- do.call(rbind, lapply(rv_files, function(p) { d <- read.csv(p, colClasses = "character")
    d$reviewer <- paste0("claude-subagent:", basename(dirname(p))); d$reviewed_at <- format(file.mtime(p), "%Y-%m-%d"); d }))
  dbWriteTable(con, "tmp_reviews", rv[, c("ein2","review_decision","review_type","review_confidence","review_notes","reviewer","reviewed_at")], overwrite = TRUE)
  x("UPDATE ein_bundle b SET review_decision = r.review_decision, review_type = r.review_type, reviewer = r.reviewer,
       reviewed_at = r.reviewed_at, review_notes = r.review_confidence || '; ' || r.review_notes,
       best_guess = CASE WHEN r.review_confidence IN ('high','medium') OR b.best_basis = 'fallback' THEN r.review_decision ELSE b.best_guess END,
       best_basis = CASE WHEN r.review_confidence IN ('high','medium') OR b.best_basis = 'fallback' THEN 'mission review' ELSE b.best_basis END,
       best_confidence = CASE WHEN r.review_confidence IN ('high','medium') OR b.best_basis = 'fallback' THEN r.review_confidence ELSE b.best_confidence END
     FROM tmp_reviews r WHERE r.ein2 = b.ein2")
}
x("ALTER TABLE ein_bundle ADD COLUMN IF NOT EXISTS best_guess_label VARCHAR; ALTER TABLE ein_bundle ADD COLUMN IF NOT EXISTS review_decision_label VARCHAR")
x("UPDATE ein_bundle SET best_guess_label = ntee_label(best_guess), review_decision_label = ntee_label(review_decision)")
x("ALTER TABLE ein_bundle ADD COLUMN review_queue VARCHAR")
x("UPDATE ein_bundle SET review_queue = CASE
     WHEN reviewer IS NOT NULL THEN 'reviewed'
     WHEN best_basis = 'fallback' AND mission IS NOT NULL AND latest_ambiguous_kind <> 'spec4' THEN 'core'
     WHEN best_basis = 'fallback' AND mission IS NOT NULL THEN 'optional: specialty x00'
     WHEN best_basis = 'code-level crosswalk' AND mission IS NOT NULL AND mission_review_code IS NULL THEN 'optional: refine code rule'
     WHEN best_confidence IN ('low') AND mission IS NOT NULL AND mission_review_code IS NULL THEN 'optional: low confidence'
     ELSE 'none' END")

print(q("SELECT count(*) n_eins, count(mission) with_mission FROM ein_bundle"))
print(q("SELECT best_basis, best_confidence, count(*) n FROM ein_bundle GROUP BY ALL ORDER BY n DESC"))
print(q("SELECT review_queue, count(*) n FROM ein_bundle GROUP BY ALL ORDER BY n DESC"))

# ---- exports ----------------------------------------------------------------------------
cols <- setdiff(dbListFields(con, "ein_bundle"), "sib_ok")
after <- function(v, col, anchor) { v <- setdiff(v, col); i <- match(anchor, v); append(v, col, i) }
cols <- after(cols, "best_guess_label", "best_guess"); cols <- after(cols, "review_decision_label", "review_decision")
sel <- paste(sprintf("\"%s\"", cols), collapse = ", ")
x(sprintf("COPY (SELECT %s FROM ein_bundle ORDER BY review_queue, latest_ambiguous_code, ein2) TO '%s/reviewer_bundle_%s.csv' (HEADER, DELIMITER ',')", sel, OUT, BUNDLE_VERSION))
qu <- q(paste("SELECT", sel, "FROM ein_bundle WHERE review_queue <> 'none' ORDER BY review_queue, latest_ambiguous_code, revenue_latest DESC NULLS LAST"))
write.csv(qu, file.path(OUT, sprintf("review_queue_%s.csv", BUNDLE_VERSION)), row.names = FALSE, na = "")
if (requireNamespace("openxlsx", quietly = TRUE)) {
  wb <- openxlsx::createWorkbook()
  for (g in unique(qu$review_queue)) {
    sh <- substr(gsub("[^A-Za-z0-9 ]", "", g), 1, 31); openxlsx::addWorksheet(wb, sh)
    openxlsx::writeDataTable(wb, sh, qu[qu$review_queue == g, ]); openxlsx::freezePane(wb, sh, firstRow = TRUE, firstCol = TRUE)
  }
  openxlsx::saveWorkbook(wb, file.path(OUT, sprintf("review_queue_%s.xlsx", BUNDLE_VERSION)), overwrite = TRUE)
}
cat("wrote", OUT, "\n")
