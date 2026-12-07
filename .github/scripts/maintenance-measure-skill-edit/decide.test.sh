#!/usr/bin/env bash
# test-scope: .github/scripts/maintenance-measure-skill-edit/decide.sh .github/workflows/maintenance-measure-skill-edit.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/maintenance-measure-skill-edit/decide.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

summary="$TMP_ROOT/summary.md"
gh_out="$TMP_ROOT/out"
win="$TMP_ROOT/win"
mkdir -p "$win/a" "$win/a2"
: >"$summary"
: >"$gh_out"

out="$(WIN="$win" A_SUM=bad A2_SUM=bad B_SUM="" EDIT_SUM="" PROPOSE=success PROCEED=false PROPOSAL="" SCAN=skipped \
  GITHUB_STEP_SUMMARY="$summary" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -qF 'gate: measure-baseline: pass a left no verified result' "$summary"; then
  ok "stops cleanly when pass a manifest is missing"
else
  fail "missing pass a manifest: rc=$rc out='$out' summary='$(cat "$summary")'"
fi

make_pass() {
  local dir="$1"
  mkdir -p "$dir"
  printf '{}\n' >"$dir/results.json"
  printf 'summary\n' >"$dir/summary.md"
  printf 'valid\n' >"$dir/validity.txt"
  local sums
  sums="$(cd "$dir" && find . -type f ! -name manifest.sha256 -print0 | sort -z | xargs -0 sha256sum)"
  printf '%s\n' "$sums" >"$dir/manifest.sha256"
  sha256sum <"$dir/manifest.sha256" | awk '{print $1}'
}

a_sum="$(make_pass "$win/a")"
a2_sum="$(make_pass "$win/a2")"
b_sum="$(make_pass "$win/b")"
printf 'diff\n' >"$win/edit.patch"
edit_sum="$(sha256sum <"$win/edit.patch" | awk '{print $1}')"

WORK="$TMP_ROOT/work"
mkdir -p "$WORK/.base/plugins/evals/skills/plugin-eval/scripts"
printf 'import sys\nprint("win")\nsys.exit(0)\n' >"$WORK/.base/plugins/evals/skills/plugin-eval/scripts/win-test.py"
: >"$summary"
: >"$gh_out"
out="$(cd "$WORK" && WIN="$win" A_SUM="$a_sum" A2_SUM="$a2_sum" B_SUM="$b_sum" EDIT_SUM="$edit_sum" \
  PROPOSE=success PROCEED=true PROPOSAL=123 SCAN=success \
  GITHUB_STEP_SUMMARY="$summary" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$gh_out")" == "win=true" ]]; then
  ok "records win=true when verified passes and win-test.py exit 0"
else
  fail "verified win path failed: rc=$rc out='$out' gh_out='$(cat "$gh_out")'"
fi

test_harness::report
