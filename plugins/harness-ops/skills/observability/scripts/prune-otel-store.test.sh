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

if [[ $FAILED -eq 0 ]]; then
  printf '\nAll %d cases passed.\n' "$CASE_NUM"
  exit 0
fi
printf '\n%d of %d cases FAILED.\n' "$FAILED" "$CASE_NUM" >&2
exit 1
