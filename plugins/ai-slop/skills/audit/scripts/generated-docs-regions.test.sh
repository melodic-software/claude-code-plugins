#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DETECT="$SCRIPT_DIR/detect.sh"
REPO_ROOT="$SCRIPT_DIR"
while [[ -n "$REPO_ROOT" && ! -f "$REPO_ROOT/.claude-plugin/marketplace.json" ]]; do REPO_ROOT="${REPO_ROOT%/*}"; done
[[ -n "$REPO_ROOT" ]] || {
  echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
  exit 2
}
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

export HOME="$TEST_TMPDIR/home"
export CLAUDE_PROJECT_DIR="$TEST_TMPDIR/noconfig"
mkdir -p "$HOME" "$CLAUDE_PROJECT_DIR"

DOCS=(
  docs/catalog.md
  docs/skill-cheat-sheet.md
  docs/native-surfaces.md
  plugins/harness-ops/evals/fixtures/an-native-surfaces.md
  plugins/sql-server/reference/read-safety-measurement.md
)

# shellcheck source=lib/test-helpers.sh
source "$SCRIPT_DIR/lib/test-helpers.sh"
EXPECTED_CASES=$((${#DOCS[@]} * 3))

EM=$'\xe2\x80\x94'

for doc in "${DOCS[@]}"; do
  fixture="$TEST_TMPDIR/$(basename "$doc")"
  awk -v inside="Planted inside ${EM} sentinel-inside." -v outside="Planted outside ${EM} sentinel-outside." '
    { print }
    !planted && /^<!-- BEGIN GENERATED:[^>]*-->$/ { print ""; print inside; print ""; planted = 1 }
    END { print ""; print outside }
  ' "$REPO_ROOT/$doc" >"$fixture"
  out="$(bash "$DETECT" "$fixture" 2>&1)"
  planted="$(grep -c 'sentinel-inside' "$fixture")"
  assert_contains "$doc: carries a standalone BEGIN GENERATED marker" "planted=$planted" "planted=1"
  assert_not_contains "$doc: the line inside the generated block is skipped" "$out" "sentinel-inside"
  assert_contains "$doc: the line after the block is still scanned" "$out" "sentinel-outside"
done

printf '\nResult: %d/%d passed\n' "$((CASE_NUM - FAILED))" "$CASE_NUM"
if [[ "$CASE_NUM" -ne "$EXPECTED_CASES" ]]; then
  printf 'expected %d cases, ran %d\n' "$EXPECTED_CASES" "$CASE_NUM" >&2
  exit 1
fi
[[ "$FAILED" -eq 0 ]]
