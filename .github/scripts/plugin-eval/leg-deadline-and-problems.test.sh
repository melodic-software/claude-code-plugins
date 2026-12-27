#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/leg-deadline-and-problems.sh .github/scripts/upstream-apply-changelog/report-harness-problems.mjs lib/publish-gate.mjs
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
HELPER="$SCRIPT_DIR/leg-deadline-and-problems.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

out="$TEST_TMPDIR/github_output"
GITHUB_OUTPUT="$out" TIMEOUT_MINUTES=45 bash "$HELPER" deadline
grep -qE '^started-at=[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$' "$out"
grep -qE '^deadline-at=[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$' "$out"
grep -Fxq 'timeout-minutes=45' "$out"

jsonl="$TEST_TMPDIR/harness-problems.jsonl"
summary="$TEST_TMPDIR/step-summary.md"
printf '%s\n' '{"kind":"missing_file","detail":"fixture missing","summary":"missing_file: fixture missing"}' >"$jsonl"
PROBLEMS_JSONL="$jsonl" \
  RUNNER_TEMP_DIR="$TEST_TMPDIR" \
  REPORTER_SCRIPT="$REPO_ROOT/.github/scripts/upstream-apply-changelog/report-harness-problems.mjs" \
  GITHUB_STEP_SUMMARY="$summary" \
  bash "$HELPER" report

grep -q 'missing\\_file: fixture missing' "$summary"
echo "leg-deadline-and-problems: all checks passed"
