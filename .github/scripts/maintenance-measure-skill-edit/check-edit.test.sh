#!/usr/bin/env bash
# test-scope: .github/scripts/maintenance-measure-skill-edit/check-edit.sh .github/workflows/maintenance-measure-skill-edit.yml
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/maintenance-measure-skill-edit/check-edit.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

summary="$TMP_ROOT/summary.md"
gh_out="$TMP_ROOT/out"
: >"$summary"
: >"$gh_out"
out="$(FILE="$TMP_ROOT/missing.json" WANT=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
  PLUGIN=demo SKILL=alpha BASE_SHA=0000000000000000000000000000000000000000 OUT="$TMP_ROOT/edit" \
  GITHUB_STEP_SUMMARY="$summary" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 ]] && grep -qF 'gate: scan: the proposal artifact holds no proposal.json' "$summary"; then
  ok "refuses missing proposal file"
else
  fail "missing proposal: rc=$rc out='$out' summary='$(cat "$summary")'"
fi

prop="$TMP_ROOT/proposal.json"
printf '{}\n' >"$prop"
: >"$summary"
out="$(FILE="$prop" WANT=0000000000000000000000000000000000000000000000000000000000000000 \
  PLUGIN=demo SKILL=alpha BASE_SHA=0000000000000000000000000000000000000000 OUT="$TMP_ROOT/edit" \
  GITHUB_STEP_SUMMARY="$summary" GITHUB_OUTPUT="$gh_out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 ]] && grep -qF 'does not match the SHA-256' "$summary"; then
  ok "refuses proposal with mismatched SHA-256"
else
  fail "mismatched SHA-256: rc=$rc out='$out' summary='$(cat "$summary")'"
fi

test_harness::report
