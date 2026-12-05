#!/usr/bin/env bash
# test-scope: scripts/run-lint-repo-hygiene.sh scripts/lib/hygiene-runner.sh scripts/aggregate-hygiene-results.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/run-lint-repo-hygiene.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

gates="$(bash "$SCRIPT" --list-gates)"
count="$(printf '%s\n' "$gates" | grep -c '[^[:space:]]')"
if [[ "$count" -eq 40 ]]; then
  ok "--list-gates prints all 40 consolidated lint-repo hygiene gates"
else
  bad "--list-gates prints all 40 consolidated lint-repo hygiene gates" "got count=$count"
fi

if grep -qx 'adr-numbers' <<<"$gates" && grep -qx 'runner-policy' <<<"$gates" && grep -qx 'lint-ratchets' <<<"$gates" && grep -qx 'vocabulary' <<<"$gates" && grep -qx 'test-plan-corpus' <<<"$gates"; then
  ok "--list-gates includes both unconditional and workflow-gated checks"
else
  bad "--list-gates includes both unconditional and workflow-gated checks" "$gates"
fi

out_dir="$TMP_ROOT/hygiene"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  DIFF_BASE="" LINT_REPO_HYGIENE_ONLY="reference-verify" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && -f "$out_dir/reference-verify.log" ]]; then
  ok "running a single passing gate succeeds and captures its log under the gate name"
else
  bad "running a single passing gate succeeds and captures its log under the gate name" "rc=$rc out=$out"
fi

: >"$TMP_ROOT/summary.md"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  LINT_REPO_HYGIENE_ONLY="nonexistent-gate" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
# shellcheck disable=SC2016 # literal Markdown backticks
if [[ "$rc" -ne 0 && "$out" == *"::error title=nonexistent-gate failed::"* ]] && grep -q '### `nonexistent-gate` failed' "$TMP_ROOT/summary.md"; then
  ok "a failing gate exits non-zero and emits per-gate annotation and job summary"
else
  bad "a failing gate exits non-zero and emits per-gate annotation and job summary" "rc=$rc out=$out"
fi

par_tmp="$TMP_ROOT/par-tmp"
par_out_dir="$TMP_ROOT/par-hygiene"
mkdir -p "$par_tmp"
: >"$TMP_ROOT/par-summary.md"
out="$(TMPDIR="$par_tmp" HYGIENE_JOBS=2 HYGIENE_OUTPUT_DIR="$par_out_dir" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/par-summary.md" DIFF_BASE="" \
  LINT_REPO_HYGIENE_ONLY="reference-verify nonexistent-gate stale-base-overlap" \
  bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
pos1="${out%%::group::reference-verify*}"
pos2="${out%%::group::nonexistent-gate*}"
pos3="${out%%::group::stale-base-overlap*}"
# shellcheck disable=SC2016 # literal Markdown backticks
if [[ "$rc" -ne 0 ]] &&
  [[ -f "$par_out_dir/reference-verify.log" && -f "$par_out_dir/nonexistent-gate.log" && -f "$par_out_dir/stale-base-overlap.log" ]] &&
  [[ "${#pos1}" -lt "${#pos2}" && "${#pos2}" -lt "${#pos3}" ]] &&
  [[ "$out" == *"::error title=nonexistent-gate failed::"* ]] &&
  [[ "$out" != *"::error title=reference-verify failed::"* ]] &&
  grep -q '### `nonexistent-gate` failed' "$TMP_ROOT/par-summary.md" &&
  [[ -z "$(ls -A "$par_tmp")" ]]; then
  ok "parallel execution (HYGIENE_JOBS=2) preserves declared order, log capture, exit aggregation, and temp cleanup"
else
  bad "parallel execution (HYGIENE_JOBS=2) preserves declared order, log capture, exit aggregation, and temp cleanup" "rc=$rc leftover=$(ls -A "$par_tmp") out=$out"
fi

serial_out_dir="$TMP_ROOT/serial-hygiene"
: >"$TMP_ROOT/serial-summary.md"
out="$(HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$serial_out_dir" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/serial-summary.md" DIFF_BASE="" \
  LINT_REPO_HYGIENE_ONLY="reference-verify stale-base-overlap" \
  bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && -f "$serial_out_dir/reference-verify.log" && -f "$serial_out_dir/stale-base-overlap.log" ]]; then
  ok "HYGIENE_JOBS=1 serial fallback succeeds and captures each gate log"
else
  bad "HYGIENE_JOBS=1 serial fallback succeeds and captures each gate log" "rc=$rc out=$out"
fi

out="$(HYGIENE_JOBS=0 LINT_REPO_HYGIENE_ONLY="reference-verify" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "invalid HYGIENE_JOBS exits 2"
else
  bad "invalid HYGIENE_JOBS exits 2" "rc=$rc out=$out"
fi

out="$(bash "$SCRIPT" --bogus 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "unknown CLI flag exits 2"
else
  bad "unknown CLI flag exits 2" "rc=$rc out=$out"
fi

test_harness::report
