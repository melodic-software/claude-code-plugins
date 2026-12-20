#!/usr/bin/env bash
# test-scope: scripts/run-check-skills-hygiene.sh scripts/lib/hygiene-runner.sh scripts/aggregate-hygiene-results.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/run-check-skills-hygiene.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

gates="$(bash "$SCRIPT" --list-gates)"
count="$(printf '%s\n' "$gates" | grep -c '[^[:space:]]')"
if [[ "$count" -eq 12 ]]; then
  ok "--list-gates prints all 12 consolidated check-skills hygiene gates"
else
  bad "--list-gates prints all 12 consolidated check-skills hygiene gates" "got count=$count"
fi

if grep -qx 'detector-findings-crosswalk' <<<"$gates" && grep -qx 'spoke-heading-cites' <<<"$gates" && grep -qx 'skill-size-ratchets' <<<"$gates" && grep -qx 'eval-cases' <<<"$gates" && grep -qx 'precompute-compose' <<<"$gates"; then
  ok "--list-gates includes expected skill hygiene gates"
else
  bad "--list-gates includes expected skill hygiene gates" "$gates"
fi

out_dir="$TMP_ROOT/hygiene"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  GITHUB_EVENT_NAME=workflow_dispatch \
  CHECK_SKILLS_HYGIENE_ONLY="changed-skills" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && -f "$out_dir/changed-skills.log" ]]; then
  ok "running a single passing gate succeeds and captures its log"
else
  bad "running a single passing gate succeeds and captures its log" "rc=$rc out=$out"
fi

: >"$TMP_ROOT/summary.md"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  CHECK_SKILLS_HYGIENE_ONLY="nonexistent-gate" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
# shellcheck disable=SC2016 # literal Markdown backticks
if [[ "$rc" -ne 0 && "$out" == *"::error title=nonexistent-gate failed::"* ]] && grep -q '### `nonexistent-gate` failed' "$TMP_ROOT/summary.md"; then
  ok "a failing gate exits non-zero and emits per-gate annotation and job summary"
else
  bad "a failing gate exits non-zero and emits per-gate annotation and job summary" "rc=$rc out=$out"
fi

out="$(bash "$SCRIPT" --bogus 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "unknown CLI flag exits 2"
else
  bad "unknown CLI flag exits 2" "rc=$rc out=$out"
fi

test_harness::report
