#!/usr/bin/env bash

set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/clean.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT
unset CC_OTEL_STORE CLAUDE_PROJECT_DIR
export CC_OTEL_TEST_ROOT="$TEST_TMPDIR" CC_OTEL_STOP_CMD=true CC_OTEL_START_CMD=true CC_OTEL_RUNNING_CMD=false

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed"
  exit 0
fi

# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s: expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

PROJECT="$TEST_TMPDIR/project"
STORE="$PROJECT/.claude/observability/otel"
mkdir -p "$STORE"
now=$EPOCHSECONDS
printf '{"resourceLogs":[{"scopeLogs":[{"logRecords":[{"timeUnixNano":"%s"}]}]}]}\n' "$((now - 3600))000000000" >"$STORE/cc-logs.json"
printf '{"resourceLogs":[{"scopeLogs":[{"logRecords":[{"timeUnixNano":"%s"}]}]}]}\n' "$((now - 30 * 86400))000000000" >>"$STORE/cc-logs.json"

OUT=$(env CLAUDE_PROJECT_DIR="$PROJECT" bash "$SCRIPT" --dry-run 2>&1)
assert_eq "dry run exits 0" 0 "$?"
assert_contains "the default store is the project's .claude/observability/otel" "$OUT" "cc-logs.json: kept=1 dropped=1"
assert_eq "dry run leaves the store unchanged" 2 "$(wc -l <"$STORE/cc-logs.json" | tr -d ' ')"

OUT=$(env CLAUDE_PROJECT_DIR="$PROJECT" CC_OTEL_RETENTION_DAYS=010 CC_OTEL_BODY_RETENTION_DAYS=08 bash "$SCRIPT" --dry-run 2>&1)
assert_contains "a retention value with a leading zero is decimal" "$OUT" "body_retention_days=8"

OUT=$(env CLAUDE_PROJECT_DIR="$PROJECT" CC_OTEL_STORE="$TEST_TMPDIR/elsewhere" bash "$SCRIPT" --dry-run 2>&1)
assert_not_contains "CC_OTEL_STORE overrides the project default" "$OUT" "kept=1 dropped=1"

OUT=$(env CLAUDE_PROJECT_DIR="$PROJECT" bash "$SCRIPT" --keep-days 30 2>&1)
assert_eq "a removed flag exits 2" 2 "$?"
assert_contains "…and names --help" "$OUT" "unknown flag: --keep-days (see --help)"

OUT=$(cd "$TEST_TMPDIR" && bash "$SCRIPT" --dry-run 2>&1)
assert_eq "no repository root exits 2" 2 "$?"
assert_contains "…and says why" "$OUT" "not in a git repo"

if ((FAILED > 0)); then
  printf '%d of %d checks failed\n' "$FAILED" "$CASE_NUM" >&2
  exit 1
fi
printf 'all %d checks passed\n' "$CASE_NUM"
