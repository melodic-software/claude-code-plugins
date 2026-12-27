#!/usr/bin/env bash
set -euo pipefail

parts_dir="${1:?parts directory is required}"
out_dir="${2:?output directory is required}"
explicit_shard="${EXPLICIT_SHARD:-}"

mkdir -p "$out_dir"
: >"$out_dir/suites.tsv"
: >"$out_dir/verdicts.tsv"
: >"$out_dir/gaps.tsv"

part_dirs=()
if [[ -f "$parts_dir/meta.json" ]]; then
  part_dirs=("$parts_dir")
else
  for d in "$parts_dir"/selection-audit-*; do
    [[ -d "$d" ]] && part_dirs+=("$d")
  done
fi

first_meta=""
part_count=0
for d in "${part_dirs[@]}"; do
  part_count=$((part_count + 1))
  if [[ -f "$d/suites.tsv" ]]; then
    cat "$d/suites.tsv" >>"$out_dir/suites.tsv"
  fi
  if [[ -f "$d/verdicts.tsv" ]]; then
    cat "$d/verdicts.tsv" >>"$out_dir/verdicts.tsv"
  fi
  if [[ -f "$d/gaps.tsv" ]]; then
    cat "$d/gaps.tsv" >>"$out_dir/gaps.tsv"
  fi
  if [[ -z "$first_meta" && -f "$d/meta.json" ]]; then
    first_meta="$d/meta.json"
  fi
done

if [[ -z "$first_meta" ]]; then
  echo "::error::no selection-audit meta.json artifacts found under $parts_dir" >&2
  exit 2
fi

if ((part_count == 1)); then
  cp "$first_meta" "$out_dir/meta.json"
else
  day_shard="${explicit_shard:-$(($(date -u +%s) / 86400 % 7))/7}"
  gaps_count=$(wc -l <"$out_dir/gaps.tsv")
  gaps_count=$((gaps_count + 0))
  jq --arg shard "$day_shard" --argjson gaps "$gaps_count" \
    '.shard = $shard | .gaps_count = $gaps | .outcome = (if $gaps > 0 then "gaps" else "clean" end)' \
    "$first_meta" >"$out_dir/meta.json"
fi
