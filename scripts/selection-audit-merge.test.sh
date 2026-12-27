#!/usr/bin/env bash
# test-scope: scripts/selection-audit-merge.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/selection-audit-merge.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/parts/selection-audit-1-0" "$TMP/parts/selection-audit-1-1"
printf 's1.test.sh\t0\n' >"$TMP/parts/selection-audit-1-0/suites.tsv"
printf 's2.test.sh\t0\n' >"$TMP/parts/selection-audit-1-1/suites.tsv"
printf 'f1\tok\n' >"$TMP/parts/selection-audit-1-0/verdicts.tsv"
printf 'f2\tok\n' >"$TMP/parts/selection-audit-1-1/verdicts.tsv"
printf 's1.test.sh\tf1\tmissed\n' >"$TMP/parts/selection-audit-1-0/gaps.tsv"
: >"$TMP/parts/selection-audit-1-1/gaps.tsv"
printf '{"shard":"0/28","commit":"abc","run_url":"","outcome":"gaps","gaps_count":1,"explicit_suites":false}\n' >"$TMP/parts/selection-audit-1-0/meta.json"
printf '{"shard":"1/28","commit":"abc","run_url":"","outcome":"clean","gaps_count":0,"explicit_suites":false}\n' >"$TMP/parts/selection-audit-1-1/meta.json"

if EXPLICIT_SHARD="0/7" bash "$SCRIPT" "$TMP/parts" "$TMP/merged" &&
  [[ "$(wc -l <"$TMP/merged/suites.tsv")" -eq 2 ]] &&
  [[ "$(jq -r '.shard' "$TMP/merged/meta.json")" == "0/7" ]] &&
  [[ "$(jq -r '.gaps_count' "$TMP/merged/meta.json")" == "1" ]]; then
  ok "merges multiple subshards into combined TSVs and meta.json"
else
  fail "multi-shard merge failed: $(cat "$TMP/merged/meta.json" 2>/dev/null)"
fi

mkdir -p "$TMP/single-flat"
printf 's3.test.sh\t0\n' >"$TMP/single-flat/suites.tsv"
printf 'f3\tok\n' >"$TMP/single-flat/verdicts.tsv"
: >"$TMP/single-flat/gaps.tsv"
printf '{"shard":"0/1","commit":"def","run_url":"","outcome":"clean","gaps_count":0,"explicit_suites":false}\n' >"$TMP/single-flat/meta.json"

if EXPLICIT_SHARD="0/1" bash "$SCRIPT" "$TMP/single-flat" "$TMP/merged-flat" &&
  [[ "$(wc -l <"$TMP/merged-flat/suites.tsv")" -eq 1 ]] &&
  [[ "$(jq -r '.shard' "$TMP/merged-flat/meta.json")" == "0/1" ]]; then
  ok "handles a single flattened artifact at parts_dir/meta.json"
else
  fail "single flattened merge failed: $(cat "$TMP/merged-flat/meta.json" 2>/dev/null)"
fi

mkdir -p "$TMP/single-sub/selection-audit-2-0"
printf 's4.test.sh\t0\n' >"$TMP/single-sub/selection-audit-2-0/suites.tsv"
printf 'f4\tok\n' >"$TMP/single-sub/selection-audit-2-0/verdicts.tsv"
: >"$TMP/single-sub/selection-audit-2-0/gaps.tsv"
printf '{"shard":"0/1","commit":"ghi","run_url":"","outcome":"clean","gaps_count":0,"explicit_suites":false}\n' >"$TMP/single-sub/selection-audit-2-0/meta.json"

if EXPLICIT_SHARD="0/1" bash "$SCRIPT" "$TMP/single-sub" "$TMP/merged-sub" &&
  [[ "$(wc -l <"$TMP/merged-sub/suites.tsv")" -eq 1 ]] &&
  [[ "$(jq -r '.shard' "$TMP/merged-sub/meta.json")" == "0/1" ]]; then
  ok "handles a single artifact inside a selection-audit-* subdirectory"
else
  fail "single subdirectory merge failed: $(cat "$TMP/merged-sub/meta.json" 2>/dev/null)"
fi

test_harness::report
