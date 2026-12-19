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
if [[ "$count" -eq 46 ]]; then
  ok "--list-gates prints all 46 consolidated lint-repo hygiene gates"
else
  bad "--list-gates prints all 46 consolidated lint-repo hygiene gates" "got count=$count"
fi

if grep -qx 'adr-numbers' <<<"$gates" && grep -qx 'runner-policy' <<<"$gates" && grep -qx 'concurrency-policy' <<<"$gates" && grep -qx 'literal-ban-policy' <<<"$gates" && grep -qx 'dead-code-diff' <<<"$gates" && grep -qx 'lint-ratchets' <<<"$gates" && grep -qx 'vocabulary' <<<"$gates" && grep -qx 'test-plan-corpus' <<<"$gates" && grep -qx 'skill-prose-rules' <<<"$gates" && grep -qx 'eval-raw-transcripts' <<<"$gates" && grep -qx 'eval-upload-scan' <<<"$gates"; then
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
  GITHUB_STEP_SUMMARY="$TMP_ROOT/par-summary.md" GITHUB_EVENT_NAME="" DIFF_BASE="" \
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
  [[ "$out" != *"::error title=stale-base-overlap failed::"* ]] &&
  grep -q '### `nonexistent-gate` failed' "$TMP_ROOT/par-summary.md" &&
  [[ -z "$(ls -A "$par_tmp")" ]]; then
  ok "parallel execution (HYGIENE_JOBS=2) preserves declared order, log capture, exit aggregation, and temp cleanup"
else
  bad "parallel execution (HYGIENE_JOBS=2) preserves declared order, log capture, exit aggregation, and temp cleanup" "rc=$rc leftover=$(ls -A "$par_tmp") out=$out"
fi

serial_out_dir="$TMP_ROOT/serial-hygiene"
: >"$TMP_ROOT/serial-summary.md"
out="$(HYGIENE_JOBS=1 HYGIENE_OUTPUT_DIR="$serial_out_dir" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/serial-summary.md" GITHUB_EVENT_NAME="" DIFF_BASE="" \
  LINT_REPO_HYGIENE_ONLY="reference-verify stale-base-overlap" \
  bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && -f "$serial_out_dir/reference-verify.log" && -f "$serial_out_dir/stale-base-overlap.log" ]]; then
  ok "HYGIENE_JOBS=1 serial fallback succeeds and captures each gate log"
else
  bad "HYGIENE_JOBS=1 serial fallback succeeds and captures each gate log" "rc=$rc out=$out"
fi

errexit_ok=1
for jobs_val in 1 2; do
  errexit_dir="$TMP_ROOT/errexit-$jobs_val"
  # shellcheck disable=SC2016 # single-quoted script body intentionally expands inside subshell
  out="$(
    HYGIENE_JOBS="$jobs_val" HYGIENE_OUTPUT_DIR="$errexit_dir" GITHUB_STEP_SUMMARY="" \
      bash -c '
        set -uo pipefail
        trap "echo caller-exit-trap-intact" EXIT
        run_one_gate() {
          case "$1" in
            fail-early)
              false
              true
              ;;
            ok-gate)
              echo "ok"
              ;;
          esac
        }
        . "$1/scripts/lib/hygiene-runner.sh"
        hygiene_runner::run "$1/scripts" fail-early ok-gate
      ' _ "$ROOT" 2>&1
  )" && rc=0 || rc=$?
  if [[ "$rc" -eq 0 || "$out" != *"::error title=fail-early failed::"* || "$out" == *"::error title=ok-gate failed::"* || "$out" != *"caller-exit-trap-intact"* ]]; then
    errexit_ok=0
    bad "multi-statement gate failing before final command fails and preserves caller EXIT trap under HYGIENE_JOBS=$jobs_val" "rc=$rc out=$out"
  fi
done
if [[ "$errexit_ok" -eq 1 ]]; then
  ok "multi-statement gate failing before final command fails and preserves caller EXIT trap under HYGIENE_JOBS=1 and HYGIENE_JOBS=2"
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
