#!/usr/bin/env bash
# test-scope: scripts/run-check-plugins-hygiene.sh scripts/lib/hygiene-runner.sh scripts/aggregate-hygiene-results.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/run-check-plugins-hygiene.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

gates="$(bash "$SCRIPT" --list-gates)"
count="$(printf '%s\n' "$gates" | grep -c '[^[:space:]]')"
if [[ "$count" -eq 15 ]]; then
  ok "--list-gates prints all 15 consolidated check-plugins hygiene gates"
else
  bad "--list-gates prints all 15 consolidated check-plugins hygiene gates" "got count=$count"
fi

if grep -qx 'hook-exec-form' <<<"$gates" && grep -qx 'changelog-parity-bump' <<<"$gates" && grep -qx 'vendor-version-bump' <<<"$gates"; then
  ok "--list-gates includes expected plugin and changelog gates"
else
  bad "--list-gates includes expected plugin and changelog gates" "$gates"
fi

out_dir="$TMP_ROOT/hygiene"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  DIFF_BASE="" GITHUB_EVENT_NAME=workflow_dispatch \
  CHECK_PLUGINS_HYGIENE_ONLY="cant-fail-scan" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 0 && -f "$out_dir/cant-fail-scan.log" ]]; then
  ok "running a single passing gate succeeds and captures its log"
else
  bad "running a single passing gate succeeds and captures its log" "rc=$rc out=$out"
fi

: >"$TMP_ROOT/summary.md"
out="$(HYGIENE_OUTPUT_DIR="$out_dir" GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" \
  GITHUB_EVENT_NAME=merge_group QUEUED_PR=failure \
  CHECK_PLUGINS_HYGIENE_ONLY="changelog-parity-bump" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -ne 0 && "$out" == *"queued pull request could not be resolved"* ]]; then
  ok "merge_group bump gate fails closed when queued-pr failed"
else
  bad "merge_group bump gate fails closed when queued-pr failed" "rc=$rc out=$out"
fi

out="$(bash "$SCRIPT" --bogus 2>&1)" && rc=0 || rc=$?
if [[ "$rc" -eq 2 ]]; then
  ok "unknown CLI flag exits 2"
else
  bad "unknown CLI flag exits 2" "rc=$rc out=$out"
fi

test_harness::report
