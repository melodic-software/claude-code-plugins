#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SELF_DIR/ai-slop-report.sh"

# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"

command -v git >/dev/null 2>&1 || {
  printf 'ai-slop-report.test.sh: git is not available; nothing exercised\n' >&2
  exit 2
}

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

EM_DASH=$'\xe2\x80\x94'

mkfixture() {
  local repo
  repo="$(mktemp -d "$TEST_TMPDIR/repoXXXXXX")" || exit 2
  git_init_safe "$repo" || exit 2
  git_test_config "$repo" checkout -q -b main 2>/dev/null || true
  printf 'seed\n' >"$repo/README.md"
  commit_all "$repo" base
  git_test_config "$repo" checkout -q -b work
  printf '%s' "$repo"
}

LAST_OUTPUT=""
RUN_CODE=0
run() {
  local repo="$1" base="$2"
  shift 2
  LAST_OUTPUT="$(cd "$repo" && env GITHUB_EVENT_NAME=pull_request "$@" bash "$SCRIPT" "$base" 2>&1)"
  RUN_CODE=$?
}

commit_all() {
  git_test_config "$1" add -A >/dev/null
  git_test_config "$1" commit -qm "$2" >/dev/null
}

lacks() {
  local name="$1" needle="$2"
  if [[ "$LAST_OUTPUT" != *"$needle"* ]]; then
    ok "$name"
  else
    bad "$name" "expected output NOT to contain '$needle'; got: $LAST_OUTPUT"
  fi
}

exits() {
  local name="$1" want="$2"
  if [[ "$RUN_CODE" -eq "$want" ]]; then
    ok "$name"
  else
    bad "$name" "expected exit $want, got $RUN_CODE"
  fi
}

REPO="$(mkfixture)" || exit 2
printf 'A sentence with an em dash %s right here in the middle of it.\n' "$EM_DASH" \
  >"$REPO/docs.md"
commit_all "$REPO" change
run "$REPO" main
exits "a finding exits 0" 0
assert_output_contains "a finding is annotated as a warning on its file and line" \
  "::warning file=docs.md,line=1::ai-slop/audit/rule-em-dash:"
assert_output_contains "the total is reported" "1 ai-slop finding(s) in 1 changed markdown file(s)"

ESC_REPO="$(mkfixture)" || exit 2
printf 'An em dash %s then %%0A::error::forged in the same line.\n' "$EM_DASH" >"$ESC_REPO/esc.md"
commit_all "$ESC_REPO" esc
run "$ESC_REPO" main
assert_output_contains "a %-escape in an excerpt is encoded" "%250A::error::forged"
lacks "a %-escape in an excerpt cannot start a workflow command" " %0A::error::forged"

CLEAN_REPO="$(mkfixture)" || exit 2
printf 'A plain sentence with nothing to report in it at all.\n' >"$CLEAN_REPO/clean.md"
commit_all "$CLEAN_REPO" clean
run "$CLEAN_REPO" main
exits "a clean file exits 0" 0
lacks "a clean file annotates nothing" "::warning"
assert_output_contains "a clean file says so" "no ai-slop findings in 1 changed markdown file(s)"

SEED_REPO="$(mkfixture)" || exit 2
printf 'A sentence with an em dash %s in a file nobody changed.\n' "$EM_DASH" \
  >"$SEED_REPO/README.md"
commit_all "$SEED_REPO" seeded
git_test_config "$SEED_REPO" checkout -q main
git_test_config "$SEED_REPO" merge -q work
git_test_config "$SEED_REPO" checkout -q work
printf 'code\n' >"$SEED_REPO/tool.sh"
commit_all "$SEED_REPO" shell
run "$SEED_REPO" main
exits "a diff with no markdown exits 0" 0
lacks "a diff with no markdown annotates nothing" "::warning"
assert_output_contains "a diff with no markdown says so" "changes no markdown file"

DEL_REPO="$(mkfixture)" || exit 2
git_test_config "$DEL_REPO" rm -q README.md >/dev/null
git_test_config "$DEL_REPO" commit -qm delete >/dev/null
run "$DEL_REPO" main
exits "a deletion exits 0" 0
lacks "a deletion annotates nothing" "::warning"

CAP_REPO="$(mkfixture)" || exit 2
: >"$CAP_REPO/many.md"
for i in $(seq 1 60); do
  printf 'Sentence number %s with an em dash %s inside it for the detector.\n' \
    "$i" "$EM_DASH" >>"$CAP_REPO/many.md"
done
commit_all "$CAP_REPO" many
run "$CAP_REPO" main
exits "a capped run exits 0" 0
CAP_COUNT="$(printf '%s\n' "$LAST_OUTPUT" | grep -c '^::warning')"
if [[ "$CAP_COUNT" -eq 50 ]]; then
  ok "no more than 50 findings are annotated"
else
  bad "no more than 50 findings are annotated" "annotated $CAP_COUNT"
fi
assert_output_contains "the summary names the total, not the cap" "60 ai-slop finding(s)"

REPO2="$(mkfixture)" || exit 2
LAST_OUTPUT="$(cd "$REPO2" && env GITHUB_EVENT_NAME=push bash "$SCRIPT" "" 2>&1)"
RUN_CODE=$?
exits "empty base on push exits 0" 0
assert_output_contains "empty base on push declines with a notice" "declined on a push event"
lacks "empty base on push annotates nothing" "::warning"

MG_SHA="$(git -C "$REPO" rev-parse main)"
LAST_OUTPUT="$(cd "$REPO" && env GITHUB_EVENT_NAME=merge_group bash "$SCRIPT" "$MG_SHA" 2>&1)"
RUN_CODE=$?
exits "merge_group with commit SHA base exits 0" 0
assert_output_contains "merge_group with commit SHA base annotates findings" \
  "::warning file=docs.md,line=1::ai-slop/audit/rule-em-dash:"

run "$REPO2" origin/does-not-exist
exits "an unresolvable base ref exits 0" 0
assert_output_contains "an unresolvable base ref declines with a notice" "does not resolve"

LAST_OUTPUT="$(cd "$REPO2" && env GITHUB_EVENT_NAME=pull_request bash "$SCRIPT" 2>&1)"
RUN_CODE=$?
exits "no base ref exits 0" 0
assert_output_contains "no base ref declines with a notice" "no base ref to diff against"

run "$REPO2" main AI_SLOP_DETECTOR="$TEST_TMPDIR/absent-detector.sh"
exits "an absent detector exits 0" 0
assert_output_contains "an absent detector declines with a notice" "detector is not in this checkout"

test_harness::report
