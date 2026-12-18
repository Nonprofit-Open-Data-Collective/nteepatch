# 19_ntee_best.R
# Final product: one row per EIN with the best NTEE code, how it was picked, its confidence,
# and the workflow category.
#   1 automatic, high confidence
#   2 automatic temporary fix, flagged for review   (medium and low confidence)
#   3 queue: mission available, no usable code
#   4 flag: no usable code, no mission
# Sources, in priority order:
#   high/medium mission review (ein_bundle) > category 2 mission reviews (scripts 22-27) >
#   subsection rule for conflicts (a candidate matches the code the 501(c) subsection implies) > org's valid code history (adj_ein: single code, or
#   hybrid rule for conflicts) > other bundle resolutions for orgs with only invalid codes > none.
# Hybrid rule: mode if it holds >= 80% of the org's coded years, else the latest code held >= 3
# years, else the mode. Within-major conflicts are high confidence (84-95% acceptable in the blind
# test); cross-major conflicts are medium (rules agree / one code dominates) or low (75-80%).
# Writes table ntee_best and output/ntee_best/ (parquet + summary CSVs).
suppressPackageStartupMessages({ library(DBI); library(duckdb) })
ROOT <- "D:/BMF_NTEE_AUDIT"; OUT <- file.path(ROOT, "output/ntee_best"); dir.create(OUT, showWarnings = FALSE)
VERSION <- "v3-2026-12-17"
con <- dbConnect(duckdb(), file.path(ROOT, "bmf_ntee_audit.duckdb"))
on.exit(dbDisconnect(con, shutdown = TRUE))
dbExecute(con, sprintf("SET temp_directory='%s'", file.path(ROOT, "tmp"))); dbExecute(con, "SET memory_limit='24GB'")
x <- function(s) invisible(dbExecute(con, s)); q <- function(s) dbGetQuery(con, s)

x("CREATE OR REPLACE MACRO ntee_type(c) AS (CASE WHEN NOT is_spec(c) THEN 'RG' ELSE CASE substr(c,2,2)
     WHEN '01' THEN 'AA' WHEN '02' THEN 'MT' WHEN '03' THEN 'PA' WHEN '05' THEN 'RP'
     WHEN '11' THEN 'MS' WHEN '12' THEN 'MM' WHEN '19' THEN 'NS' ELSE 'RG' END END)")
x("CREATE OR REPLACE MACRO nteev2_sub(f) AS (CASE
     WHEN f IS NULL THEN 'UNU' WHEN f IN ('B40','B41','B42','B43','B50') THEN 'UNI' WHEN f IN ('E20','E21','E22','E24') THEN 'HOS'
     WHEN substr(f,1,1) = 'A' THEN 'ART' WHEN substr(f,1,1) = 'B' THEN 'EDU' WHEN substr(f,1,1) IN ('C','D') THEN 'ENV'
     WHEN substr(f,1,1) IN ('E','F','G','H') THEN 'HEL' WHEN substr(f,1,1) IN ('I','J','K','L','M','N','O','P') THEN 'HMS'
     WHEN substr(f,1,1) = 'Q' THEN 'IFA' WHEN substr(f,1,1) IN ('R','S','T','U','V','W') THEN 'PSB'
     WHEN substr(f,1,1) = 'X' THEN 'REL' WHEN substr(f,1,1) = 'Y' THEN 'MMB' ELSE 'UNU' END)")

x(sprintf("CREATE OR REPLACE TEMP TABLE ntee_major AS SELECT * FROM read_csv('%s/reference/lookups/ntee_code_major_group.csv', all_varchar=true)", ROOT))

# org type for the chosen field: from the latest raw code that maps to that field
x("
CREATE OR REPLACE TEMP TABLE obs_fld AS
SELECT ein2, vintage_ym, code,
  CASE WHEN kind IN ('valid3','valid3mod') THEN as_field(code)
       WHEN kind = 'spec4' AND length(final) = 5 AND final LIKE code || '%' AND ntee_valid(spec_field(final)) THEN spec_field(final)
       WHEN kind = 'spec4' AND ntee_valid(spec_field(code)) AND NOT is_spec(spec_field(code)) THEN spec_field(code)
       WHEN kind = 'five' AND is_spec(code) AND ntee_valid(spec_field(code)) THEN spec_field(code)
       WHEN kind = 'five' AND ntee_valid(substr(code,1,3)) THEN as_field(substr(code,1,3)) END fld
FROM rc_obs WHERE code IS NOT NULL")

# subsection rule (pilot: 94% acceptable when it fires; 501(c)(7) 81% -> medium)
x("CREATE OR REPLACE TEMP TABLE sub_pref AS SELECT * FROM (VALUES
  ('05',1,'J40'),('05',2,'J00'),('05',3,'K'),('06',1,'S41'),('06',2,'S40'),('06',3,'S00'),
  ('07',1,'N50'),('07',2,'B83'),('07',3,'N'),('08',1,'Y41'),('08',2,'Y40'),('08',3,'Y42'),('08',4,'Y00'),
  ('09',1,'Y43'),('09',2,'Y40'),('09',3,'Y00'),('10',1,'Y42'),('10',2,'Y40'),('10',3,'Y00'),
  ('12',1,'W80'),('13',1,'Y50'),('14',1,'W61'),('19',1,'W30'),('19',2,'W00')) t(subsection, rk, prefix)")
x("CREATE OR REPLACE TEMP TABLE ein_sub AS
   SELECT l.ein2, lpad(arg_max(l.subsection, l.vintage_ym), 2, '0') subsection FROM bmf_long l
   WHERE l.subsection IS NOT NULL AND l.ein2 IN (SELECT ein2 FROM adj_ein WHERE conflict_class LIKE 'conflict%%') GROUP BY l.ein2")
x("CREATE OR REPLACE TEMP TABLE sub_hit AS
   SELECT a.ein2, s.subsection, arg_min(c.cand, p.rk * 100 + c.pos) sub_fld
   FROM adj_ein a JOIN ein_sub s USING (ein2) JOIN sub_pref p ON p.subsection = s.subsection,
        (SELECT ein2 e, unnest(string_split(candidates, ';')) cand, generate_subscripts(string_split(candidates, ';'), 1) pos FROM adj_ein
         WHERE conflict_class LIKE 'conflict%%') c
   WHERE c.e = a.ein2 AND starts_with(c.cand, p.prefix) GROUP BY a.ein2, s.subsection")
cat("subsection rule fires:", q("SELECT count(*) n FROM sub_hit")$n, "\n")

# single-code orgs whose only evidence is a padded specialty code (no NTEEFINAL, no valid code):
# padding is 44% exact / 88% acceptable in the mission check, so these are medium, not high
x("CREATE OR REPLACE TEMP TABLE pad_only AS SELECT ein2 FROM rc_obs WHERE code IS NOT NULL GROUP BY ein2
   HAVING count(*) FILTER (kind = 'spec4' AND NOT coalesce(length(final) = 5 AND final LIKE code || '%', false)) > 0
      AND count(*) FILTER ((kind = 'valid3' AND code <> 'Z99') OR kind IN ('valid3mod', 'five')
                           OR (kind = 'spec4' AND length(final) = 5 AND final LIKE code || '%')) = 0")

x("
CREATE OR REPLACE TEMP TABLE hist AS
SELECT a.ein2, a.conflict_class, a.n_fields, a.n_years, a.mode_share, a.n_rule_answers, a.seq, a.candidates,
  CASE WHEN a.conflict_class = 'single' THEN a.r_mode WHEN sh.sub_fld IS NOT NULL THEN sh.sub_fld
       WHEN a.mode_share >= 0.8 THEN a.r_mode ELSE a.r_stable_recent END fld,
  CASE WHEN a.conflict_class = 'single' AND po.ein2 IS NOT NULL THEN 'single code in history (padded specialty code only)'
       WHEN a.conflict_class = 'single' THEN 'single code in history'
       WHEN sh.sub_fld IS NOT NULL THEN 'subsection rule: 501(c)(' || sh.subsection || ') implies ' || sh.sub_fld
       WHEN a.mode_share >= 0.8 THEN 'hybrid rule: dominant code (mode share ' || a.mode_share || ')'
       WHEN a.recent_run_len >= 3 THEN 'hybrid rule: latest stable code (' || a.recent_run_len || ' yrs)'
       ELSE 'hybrid rule: mode (no stable recent code)' END AS method,
  CASE WHEN a.conflict_class = 'single' AND po.ein2 IS NOT NULL THEN 'medium'
       WHEN a.conflict_class IN ('single', 'conflict: same major') THEN 'high'
       WHEN sh.sub_fld IS NOT NULL THEN CASE WHEN sh.subsection = '07' THEN 'medium' ELSE 'high' END
       WHEN a.n_rule_answers = 1 OR a.mode_share >= 0.8 THEN 'medium' ELSE 'low' END AS confidence
FROM adj_ein a LEFT JOIN sub_hit sh USING (ein2) LEFT JOIN pad_only po USING (ein2)")
x("
CREATE OR REPLACE TEMP TABLE hist_type AS
SELECT h.ein2, arg_max(ntee_type(o.code), o.vintage_ym) org_type
FROM hist h JOIN obs_fld o ON o.ein2 = h.ein2 AND o.fld = h.fld GROUP BY h.ein2")

# category 3 mission reviews (scripts/20-21); empty table if not run yet
c3f <- file.path(ROOT, "output/mission_review/reviewed_cat3.csv")
if (file.exists(c3f)) x(sprintf("CREATE OR REPLACE TEMP TABLE c3rev AS SELECT ein2, nullif(proposed_code,'') c3_code, proposed_type c3_type,
    confidence c3_conf, reviewer c3_reviewer, notes c3_notes FROM read_csv('%s', all_varchar=true)", c3f)) else
  x("CREATE OR REPLACE TEMP TABLE c3rev (ein2 VARCHAR, c3_code VARCHAR, c3_type VARCHAR, c3_conf VARCHAR, c3_reviewer VARCHAR, c3_notes VARCHAR)")

# category 2 mission reviews (scripts 22-27)
c2f <- file.path(ROOT, "output/adjudication/reviewed_cat2.csv")
x(sprintf("CREATE OR REPLACE TEMP TABLE c2rev AS SELECT ein2, code c2_code, org_type c2_type, confidence c2_conf, source c2_source,
    reviewer c2_reviewer FROM read_csv('%s', all_varchar=true)", c2f))

x("CREATE OR REPLACE TEMP TABLE allein AS
   SELECT ein2, min(vintage_ym) first_seen, max(vintage_ym) last_seen, bool_or(code IS NOT NULL) any_code FROM rc_obs GROUP BY ein2")

x(sprintf("
CREATE OR REPLACE TABLE ntee_best AS
WITH j AS (
  SELECT e.ein2, e.first_seen, e.last_seen, e.any_code, m.ein2 IS NOT NULL has_mission,
    h.fld h_fld, h.method h_method, h.confidence h_conf, ht.org_type h_type, h.conflict_class, h.n_fields, h.seq, h.candidates,
    b.best_guess b_code, b.best_basis b_basis, b.best_confidence b_conf, b.review_type, b.latest_ambiguous_code, b.reviewer,
    r.ein2 IS NOT NULL c3_reviewed, r.c3_code, r.c3_type, r.c3_conf, r.c3_reviewer, r.c3_notes,
    r2.c2_code, r2.c2_type, r2.c2_conf, r2.c2_source, r2.c2_reviewer
  FROM allein e LEFT JOIN hist h USING (ein2) LEFT JOIN hist_type ht USING (ein2)
  LEFT JOIN ein_bundle b USING (ein2) LEFT JOIN efile_mission m USING (ein2) LEFT JOIN c3rev r USING (ein2) LEFT JOIN c2rev r2 USING (ein2)),
c AS (
  SELECT *,
    CASE WHEN c2_code IS NOT NULL THEN 'c2'   -- category 2/3 reviews with program text (scripts 22-29) take precedence
         WHEN b_basis = 'mission review' AND b_conf IN ('high','medium') THEN 'review'
         WHEN h_fld IS NOT NULL THEN 'history'
         WHEN b_code IS NOT NULL AND b_basis <> 'fallback' AND b_code <> 'Z99' THEN 'bundle'
         WHEN c3_code IS NOT NULL THEN 'c3'
         ELSE 'none' END src
  FROM j)
SELECT ein2,
  CASE src WHEN 'history' THEN h_fld WHEN 'none' THEN NULL WHEN 'c3' THEN c3_code WHEN 'c2' THEN c2_code ELSE as_field(b_code) END best_ntee,
  CASE src WHEN 'history' THEN coalesce(h_type, 'RG')
           WHEN 'none' THEN NULL
           WHEN 'c3' THEN coalesce(c3_type, 'RG')
           WHEN 'c2' THEN coalesce(c2_type, 'RG')
           ELSE coalesce(review_type, CASE WHEN is_spec(b_code) THEN ntee_type(b_code) END,
                         CASE WHEN is_spec(latest_ambiguous_code) THEN ntee_type(latest_ambiguous_code) END, 'RG') END org_type,
  CASE src WHEN 'history' THEN h_method
           WHEN 'review' THEN 'mission review (' || coalesce(reviewer, 'claude-subagent') || ')'
           WHEN 'bundle' THEN 'invalid code resolved: ' || b_basis
           WHEN 'c3' THEN 'mission review, uncoded org (' || c3_reviewer || ')'
           WHEN 'c2' THEN c2_source || CASE WHEN conflict_class LIKE 'conflict%%' THEN ', conflicting codes' ELSE '' END || ' (' || c2_reviewer || ')'
           WHEN 'none' THEN CASE WHEN c3_reviewed THEN 'mission reviewed: too vague to code'
                            WHEN any_code THEN 'no usable code (only invalid or Z99)' ELSE 'never coded' END END AS method,
  CASE src WHEN 'history' THEN h_conf WHEN 'none' THEN 'none' WHEN 'c3' THEN c3_conf WHEN 'c2' THEN c2_conf ELSE b_conf END AS confidence,
  has_mission, first_seen, last_seen, conflict_class, n_fields n_distinct_valid_codes, seq code_history, candidates, c3_notes review_notes
FROM c"))

x("ALTER TABLE ntee_best ADD COLUMN category VARCHAR; ALTER TABLE ntee_best ADD COLUMN nteev2 VARCHAR;
   ALTER TABLE ntee_best ADD COLUMN best_ntee_label VARCHAR; ALTER TABLE ntee_best ADD COLUMN flag_reason VARCHAR;
   ALTER TABLE ntee_best ADD COLUMN version VARCHAR")
x(sprintf("UPDATE ntee_best SET
  category = CASE WHEN best_ntee IS NULL AND has_mission THEN '3 queue: mission, no usable code'
                  WHEN best_ntee IS NULL THEN '4 flag: no usable code, no mission'
                  WHEN confidence = 'high' THEN '1 automatic, high confidence'
                  ELSE '2 automatic temporary, flagged' END,
  nteev2 = CASE WHEN best_ntee IS NULL THEN NULL ELSE nteev2_sub(best_ntee) || '-' || best_ntee || '-' || org_type END,
  best_ntee_label = CASE WHEN best_ntee LIKE '_00' THEN best_ntee || ' {' || (SELECT ntee_code_major_group FROM ntee_major m
                          WHERE m.ntee_code_first_character = substr(best_ntee,1,1)) || ' (general, no specific field)}'
                        ELSE ntee_label(best_ntee) END,
  flag_reason = CASE WHEN best_ntee IS NULL AND has_mission AND method LIKE 'mission reviewed%%' THEN 'mission too vague to code; needs other evidence'
                     WHEN best_ntee IS NULL AND has_mission THEN 'code from mission'
                     WHEN best_ntee IS NULL THEN 'no code and no mission; wait for new filings'
                     WHEN confidence = 'high' THEN NULL
                     WHEN conflict_class = 'conflict: different majors' THEN 'conflicting codes across major groups' ||
                          CASE WHEN has_mission THEN '; check against mission' ELSE '; no mission' END
                     ELSE confidence || ' confidence: ' || method END,
  version = '%s'", VERSION))

cnt <- q("SELECT category, method_group, confidence, count(*) n_eins FROM (
  SELECT category, confidence, CASE WHEN method LIKE 'subsection rule%%' THEN 'subsection rule (' || conflict_class || ')' WHEN method LIKE 'hybrid%%' THEN 'hybrid rule (' || conflict_class || ')' WHEN method LIKE '%%, wave W%%' THEN regexp_replace(regexp_replace(method, ', wave W[0-9]', ''), ' \\(.*$', '') ELSE regexp_replace(method, ' \\(.*$', '') END method_group
  FROM ntee_best) GROUP BY ALL ORDER BY 1, 4 DESC")
cnt$pct <- round(100 * cnt$n_eins / sum(cnt$n_eins), 2)
print(cnt, row.names = FALSE)
cat1 <- aggregate(n_eins ~ category, cnt, sum); cat1$pct <- round(100 * cat1$n_eins / sum(cat1$n_eins), 2)
cat("\n"); print(cat1, row.names = FALSE)
write.csv(cnt, file.path(OUT, "ntee_best_counts_detail.csv"), row.names = FALSE)
write.csv(cat1, file.path(OUT, "ntee_best_counts.csv"), row.names = FALSE)
x(sprintf("COPY (SELECT ein2, category, best_ntee, best_ntee_label, org_type, nteev2, method, confidence, flag_reason, has_mission,
                 conflict_class, n_distinct_valid_codes, code_history, candidates, first_seen, last_seen, version
          FROM ntee_best ORDER BY ein2) TO '%s/ntee_best_%s.parquet' (FORMAT parquet, COMPRESSION zstd)", OUT, VERSION))
# compact file for the repo: the product columns only
x(sprintf("COPY (SELECT ein2, category, best_ntee, nteev2, org_type, method, confidence, flag_reason, has_mission, version
          FROM ntee_best ORDER BY ein2) TO '%s/ntee_best_compact_%s.parquet' (FORMAT parquet, COMPRESSION zstd)", OUT, VERSION))
cat("wrote", OUT, "\n")
