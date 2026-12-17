#!/bin/sh
# Download every BMF source listed in inventory/source_inventory.csv (HTTP 200 only)
# into data/<family>/. Resumable: skips files whose size already matches.
ROOT=/d/BMF_NTEE_AUDIT
INV=$ROOT/inventory/source_inventory.csv
LOG=$ROOT/logs/download.log
{
  tail -n +2 "$INV" | awk -F, '$3==200 {print $1","$4","$5}'
  echo "ntee_resolved_crosswalk,,https://nccsdata.s3.us-east-1.amazonaws.com/crosswalks/ntee-resolved/ntee_resolved_crosswalk.parquet"
  echo "ntee_resolved_crosswalk,,https://nccsdata.s3.us-east-1.amazonaws.com/crosswalks/ntee-resolved/_manifest.json"
  echo "unified,,https://nccsdata.s3.us-east-1.amazonaws.com/unified/bmf/bmf_unified_data_dictionary.csv"
} | while IFS=, read fam bytes url; do echo "$fam|$bytes|$url"; done | \
xargs -P 6 -I{} sh -c '
  line="{}"; fam=${line%%|*}; rest=${line#*|}; bytes=${rest%%|*}; url=${rest#*|}
  dir='"$ROOT"'/data/$fam; mkdir -p "$dir"; f="$dir/$(basename "$url")"
  if [ -n "$bytes" ] && [ -f "$f" ] && [ "$(stat -c %s "$f")" = "$bytes" ]; then echo "SKIP $f"; exit 0; fi
  if curl -sSL --retry 5 --retry-delay 10 -C - -o "$f" "$url"; then echo "OK $(stat -c %s "$f") $f"; else echo "FAIL $url"; fi
' >> "$LOG" 2>&1
echo DONE >> "$LOG"
