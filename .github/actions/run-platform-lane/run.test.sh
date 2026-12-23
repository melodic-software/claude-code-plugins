#!/usr/bin/env bash
# test-scope: .github/actions/run-platform-lane/* scripts/test-windows-plan.txt .github/workflows/pr-test-platforms.yml
# test-scope: lib/hook-*.test.sh lib/hook-bash-parse-oracle-run.sh plugins/docs-naming/skills/realign-file-names/scripts/apply-rename.test.sh plugins/guardrails/hooks/*-row-parity.test.sh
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

dispatched="$(for lane in $lanes; do
  (cd "$ROOT" && LANE="$lane" STEPS_JSON="$all_steps" RUN_PLATFORM_LANE_DRY_RUN=1 bash "$RUNNER")
done | sed -n 's|^DRY_RUN: bash ||p' | LC_ALL=C sort | uniq -c | awk '{ print $1, $2 }')"
wrong=""
while IFS= read -r suite; do
  parts="$(grep -c " $suite@" "$PLAN" || true)"
  grep -Fxq "$((parts ? parts : 1)) $suite" <<<"$dispatched" || wrong+=" $suite"
done < <(cd "$ROOT" && printf '%s\n' lib/hook-*.test.sh && awk '/^test-windows-/ && $2 ~ /\.test\.sh/ { sub(/@.*/, "", $2); print $2 }' "$PLAN" | grep -v '^lib/hook-' | LC_ALL=C sort -u)
if [[ -z "$wrong" ]]; then
  ok "every planned shell suite and every lib/hook-*.test.sh is dispatched exactly once per part"
else
  fail "not dispatched exactly once per part:$wrong"
fi

wrong=""
while IFS= read -r suite; do
  reader="$suite"
  [[ "$suite" != lib/hook-bash-parse-oracle-?.test.sh ]] || reader=lib/hook-bash-parse-oracle-run.sh
  grep -q 'SUITE_SHARD\|suite_shard_init' "$ROOT/$reader" || wrong+=" $suite"
done < <(sed -n 's/^test-windows-[^ ]* \([^ @]*\.test\.sh\)@.*/\1/p' "$PLAN" | LC_ALL=C sort -u)
if [[ -z "$wrong" ]]; then
  ok "every shell suite the plan splits reads SUITE_SHARD"
else
  fail "split in the plan, and every part would run all of it, as SUITE_SHARD is not read:$wrong"
fi

PART_RUNNER="$ROOT/.github/actions/run-platform-lane/run-unittest-part.py"
part_tmp="$(mktemp -d)"
trap 'rm -rf "$part_tmp"' EXIT
mkdir "$part_tmp/tests"
printf 'import unittest\n\n\nclass A(unittest.TestCase):\n    def test_a(self): pass\n    def test_b(self): pass\n    def test_c(self): pass\n' >"$part_tmp/tests/test_one.py"
printf 'import unittest\n\n\nclass B(unittest.TestCase):\n    def test_a(self): pass\n    def test_z(self): self.fail()\n' >"$part_tmp/tests/test_two.py"
part_ids() { python3 "$PART_RUNNER" "$1" "$part_tmp/tests" test_one.py 'test_t*.py' --list | tr -d '\r'; }
whole="$(part_ids 1/1)"
first="$(part_ids 1/2)"
second="$(part_ids 2/2)"
if [[ "$(wc -l <<<"$whole")" -eq 5 && "$(LC_ALL=C sort <<<"$first"$'\n'"$second")" == "$whole" ]]; then
  ok "run-unittest-part.py: two parts together hold each of the 5 tests once"
else
  fail "run-unittest-part.py parts: 1/2: $first; 2/2: $second"
fi
part_rcs=""
for part in 1/2 2/2 1/1 3/2 6/6; do
  rc=0
  python3 "$PART_RUNNER" "$part" "$part_tmp/tests" test_one.py 'test_t*.py' >/dev/null 2>&1 || rc=$?
  part_rcs+="$part=$rc "
done
if [[ "$part_rcs" == "1/2=1 2/2=0 1/1=1 3/2=2 6/6=1 " ]]; then
  ok "run-unittest-part.py fails for the part with the failing test, a bad part and an empty part"
else
  fail "run-unittest-part.py exit codes: $part_rcs"
fi

PWSH_RUNNER="$ROOT/.github/actions/run-platform-lane/run-pwsh.ps1"
delegated="$(awk '
  /Delegated to shell: pwsh step/ {
    for (i = 1; i <= n; i++) print buf[i]
    n = 0
    next
  }
  /^[[:space:]]*test-windows-\*:[^[:space:]|)]+/ {
    line = $0
    sub(/^[[:space:]]*/, "", line)
    sub(/[[:space:]]*\\?$/, "", line)
    sub(/\)$/, "", line)
    sub(/[[:space:]]*\|$/, "", line)
    sub(/^[^:]*:/, "", line)
    buf[++n] = line
    next
  }
  /;;/ { n = 0 }
' "$RUNNER")"
if [[ -z "$delegated" ]]; then
  fail "expected at least one delegated PowerShell key in run.sh"
else
  while IFS= read -r path; do
    [[ -n "$path" ]] || continue
    if grep -qF "'$path'" "$PWSH_RUNNER"; then
      ok "run-pwsh.ps1 handles delegated key $path"
    else
      fail "run.sh delegates $path but run-pwsh.ps1 has no matching switch arm"
    fi
  done <<<"$delegated"
fi

test_harness::report
