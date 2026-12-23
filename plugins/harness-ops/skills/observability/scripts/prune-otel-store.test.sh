#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/observability/scripts/prune-otel-store.sh plugins/harness-ops/skills/observability/otel/prune-otel-store.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/prune-otel-store.sh"

# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s\n      expected: %q\n      got:      %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

out="$(bash "$SCRIPT" --help 2>&1)"
assert_exit "--help through the public entry exits 0" 0 "$?"
assert_contains "--help prints the prune's usage line" "$out" "Usage: prune-otel-store.sh"

bash "$SCRIPT" --bogus >/dev/null 2>&1
assert_exit "an unknown flag keeps the prune's exit 2" 2 "$?"

TMP="$(mktemp -d)" || exit 1
trap 'rm -rf "$TMP"' EXIT
awk -v start="$(($(date +%s) - 86400))" 'BEGIN {
  pad = sprintf("%900s", ""); gsub(/ /, "p", pad)
  for (i = 0; i < 1400; i++)
    printf "{\"resourceLogs\":[{\"scopeLogs\":[{\"logRecords\":[{\"timeUnixNano\":\"%d000000000\",\"body\":{\"stringValue\":\"%s\"}}]}]}]}\n", start + i, pad
}' >"$TMP/cc-logs.json"
capped() {
  CC_OTEL_STORE="$TMP" CC_OTEL_HOT_MAX_MB=1 CC_OTEL_HOT_TOTAL_MAX_MB="$1" bash "$SCRIPT" --dry-run 2>&1
}
file_only="$(capped 0)"
both="$(capped 1)"
assert_contains "a file over the per-file cap is size-pruned" "$file_only" "cc-logs.json: size_prune cutoff_epoch_seconds="
assert_eq "an equal total cap cuts the over-cap file at the same line" \
  "$(grep -F "cc-logs.json: " <<<"$file_only")" "$(grep -F "cc-logs.json: " <<<"$both")"
assert_contains "an equal total cap still reports the per-file cap" "$both" "hot_max_mb=1"

if [[ $FAILED -eq 0 ]]; then
  printf '\nAll %d cases passed.\n' "$CASE_NUM"
  exit 0
fi
printf '\n%d of %d cases FAILED.\n' "$FAILED" "$CASE_NUM" >&2
exit 1
