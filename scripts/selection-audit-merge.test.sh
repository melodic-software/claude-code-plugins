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

test_harness::report
