#!/usr/bin/env bash
# test-scope: .github/actions/run-platform-lane/* scripts/test-windows-plan.txt .github/workflows/pr-test-platforms.yml
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
RUNNER="$ROOT/.github/actions/run-platform-lane/run.sh"
PLAN="$ROOT/scripts/test-windows-plan.txt"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

all_steps="$(awk '!/^[[:blank:]]*(#|$)/ { print $2 }' "$PLAN" | LC_ALL=C sort -u | jq -R . | jq -s -c .)"
lanes="$(awk '!/^[[:blank:]]*(#|$)/ { print $1 }' "$PLAN" | LC_ALL=C sort -u)"

for lane in $lanes; do
  expected="$(awk -v l="$lane" '!/^[[:blank:]]*(#|$)/ && $1 == l { n++ } END { print n + 0 }' "$PLAN")"
  out="$(cd "$ROOT" && LANE="$lane" STEPS_JSON="$all_steps" RUN_PLATFORM_LANE_DRY_RUN=1 bash "$RUNNER" 2>&1)"
  if [[ "$out" == *"run-platform-lane: executed ${expected} step(s) in ${lane}"* ]]; then
    ok "$lane dispatches all $expected planned step(s) cleanly"
  else
    fail "$lane dispatch mismatch (expected $expected): $out"
  fi
done

lanes_running() {
  local lane
  for lane in $lanes; do
    (cd "$ROOT" && LANE="$lane" STEPS_JSON="$all_steps" RUN_PLATFORM_LANE_DRY_RUN=1 bash "$RUNNER") |
      sed -n "s|^DRY_RUN: bash .*/$1\$|$lane|p"
  done
}
reap_lanes="$(lanes_running worktree-reap.test.sh)"
hold_lanes="$(lanes_running worktree-reap-hold.test.sh)"
if [[ -n "$reap_lanes" && -n "$hold_lanes" && "$reap_lanes" != "$hold_lanes" ]]; then
  ok "the two longest worktree suites run in separate lanes ($reap_lanes, $hold_lanes)"
else
  fail "the two longest worktree suites need separate lanes, or a slow runner cancels the job: worktree-reap in '$reap_lanes', worktree-reap-hold in '$hold_lanes'"
fi

unknown_rc=0
(cd "$ROOT" && LANE="test-windows-rename-1" STEPS_JSON='["unknown.bin"]' RUN_PLATFORM_LANE_DRY_RUN=1 bash "$RUNNER" >/dev/null 2>&1) || unknown_rc=$?
if [[ "$unknown_rc" -eq 0 ]]; then
  ok "unplanned keys outside the lane are ignored cleanly"
else
  fail "unexpected exit $unknown_rc on unrelated step key"
fi

PWSH_RUNNER="$ROOT/.github/actions/run-platform-lane/run-pwsh.ps1"
delegated="$(awk '
  /Delegated to shell: pwsh step/ {
    for (i = 1; i <= n; i++) print buf[i]
    n = 0
    next
  }
  /^[[:space:]]*(test-windows-[a-z0-9-]+:[^[:space:]|)]+)/ {
    line = $0
    sub(/^[[:space:]]*/, "", line)
    sub(/[[:space:]]*\\?$/, "", line)
    sub(/\)$/, "", line)
    sub(/[[:space:]]*\|$/, "", line)
    buf[++n] = line
    next
  }
  /;;/ { n = 0 }
' "$RUNNER")"
if [[ -z "$delegated" ]]; then
  fail "expected at least one delegated PowerShell key in run.sh"
else
  while IFS= read -r pair; do
    [[ -n "$pair" ]] || continue
    if grep -qF "'$pair'" "$PWSH_RUNNER"; then
      ok "run-pwsh.ps1 handles delegated key $pair"
    else
      fail "run.sh delegates $pair but run-pwsh.ps1 has no matching switch arm"
    fi
  done <<<"$delegated"
fi

test_harness::report
