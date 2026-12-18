#!/usr/bin/env bash
# test-scope: scripts/check-eval-upload-scan.mjs lib/publish-gate.mjs
set -uo pipefail
unset CHECK_DATA_ROOT

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh" || exit 2

SCRIPT="$SELF_DIR/check-eval-upload-scan.sh"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

assert_eq() {
  local name="$1" got="$2" want="$3"
  if [[ "$got" == "$want" ]]; then ok "$name"; else bad "$name" "want '$want', got '$got'"; fi
}

assert_contains() {
  local name="$1" hay="$2" needle="$3"
  if [[ "$hay" == *"$needle"* ]]; then ok "$name"; else bad "$name" "missing '$needle' in '$hay'"; fi
}

assert_lacks() {
  local name="$1" hay="$2" needle="$3"
  if [[ "$hay" != *"$needle"* ]]; then ok "$name"; else bad "$name" "'$needle' is in '$hay'"; fi
}

run_check() {
  RC=0
  CHECK_DATA_ROOT="$1" bash "$SCRIPT" --check >"$TMP/out" 2>"$TMP/err" || RC=$?
  OUT="$(cat "$TMP/out")"
  ERR="$(cat "$TMP/err")"
}

t=""
new_tree() {
  fixture_tree::build t --git --plugins --label eval-upload-scan || exit 2
  mkdir -p "$t/plugins/demo/evals/case-1" "$t/plugins/demo/skills/run/evals/case-2" "$t/plugins/demo/tests"
  printf 'prompt: synthetic prompt\n' >"$t/plugins/demo/evals/case-1/prompt.md"
}

track() {
  git_test_config "$t" add -A >/dev/null || exit 2
}

keyword="to""ken"
value="card""_visa"
assignment="charge(amount=4200, $keyword=\"$value\")"
gh_value="gh""p_$(printf 'a1B2%.0s' {1..9})"

new_tree
printf 'charge(amount=4200, source="%s")\napi_%s="%s"\n' "$value" "$keyword" "$value" >"$t/plugins/demo/evals/case-1/seed.sh"
printf '\211PNG\r\n\032\n\000\001\377\376\n' >"$t/plugins/demo/evals/case-1/card.png"
printf '%s\n' "$assignment" >"$t/plugins/demo/tests/outside.txt"
track
printf '%s\n' "$assignment" >"$t/plugins/demo/evals/case-1/untracked.txt"
run_check "$t"
assert_eq "a clean tree with a binary file, an outside file and an untracked file exits 0" "$RC" "0"
assert_contains "a clean tree prints the tracked eval file count on stdout" "$OUT" "3 eval file(s) clean"
assert_eq "a clean tree prints nothing on stderr" "$ERR" ""

new_tree
printf 'first\n%s\n' "$assignment" >"$t/plugins/demo/evals/case-1/seed.sh"
printf 'one\ntwo\n%s\n' "$assignment" >"$t/plugins/demo/skills/run/evals/case-2/prompt.md"
track
run_check "$t"
assert_eq "a planted assignment exits 1" "$RC" "1"
assert_contains "a plugin eval line is named by file and line" "$ERR" "plugins/demo/evals/case-1/seed.sh:2: "
assert_contains "the same line in a skill eval is named too" "$ERR" "plugins/demo/skills/run/evals/case-2/prompt.md:3: "
assert_contains "the finding says what to change" "$ERR" "make the value shorter than 8 characters"
assert_lacks "the matched value is not printed" "$ERR$OUT" "$value"

new_tree
printf 'key: %s\n' "$gh_value" >"$t/plugins/demo/evals/case-1/binary.dat"
printf '\000\001\n' >>"$t/plugins/demo/evals/case-1/binary.dat"
track
run_check "$t"
assert_eq "a credential format in a binary file exits 1" "$RC" "1"
assert_contains "a credential format is named by rule, file and line" "$ERR" "plugins/demo/evals/case-1/binary.dat:1: the eval upload scan blocks a report that quotes this line (rule: GitHub token)"
assert_lacks "the credential value is not printed" "$ERR$OUT" "$gh_value"

new_tree
printf '%s: &quot;%s&quot;\n' "$keyword" "$value" >"$t/plugins/demo/evals/case-1/page.html"
track
run_check "$t"
assert_eq "an assignment the file already holds HTML-escaped exits 1" "$RC" "1"

assert_blocks_only_rendered() {
  local name="$1" line="$2"
  new_tree
  printf 'first\n%s\nlast\n' "$line" >"$t/plugins/demo/evals/case-1/seed.md"
  track
  run_check "$t"
  assert_eq "$name exits 1" "$RC" "1"
  assert_contains "$name is named by file, line and rule" "$ERR" "plugins/demo/evals/case-1/seed.md:2: the eval upload scan blocks a report that quotes this line (rule: netrc password)"
}
assert_blocks_only_rendered "a line that blocks HTML-escaped after the evidence tag" 'machine h login u password "x"'
assert_blocks_only_rendered "a list item that blocks once Markdown drops its marker" '- password hunter2hunter'
assert_blocks_only_rendered "a heading that blocks once Markdown drops its marker" '## password hunter2hunter'
new_tree
printf '%s\n' '**password**: "abcdefghij"' >"$t/plugins/demo/evals/case-1/seed.md"
track
run_check "$t"
assert_eq "an assignment split by emphasis markers exits 1" "$RC" "1"
assert_contains "an assignment split by emphasis markers is named by rule" "$ERR" "seed.md:1: the eval upload scan blocks a report that quotes this line (rule: assignment hidden by markup or escapes)"
assert_blocks_only_rendered "a line that blocks only HTML-escaped inside an evidence block" '  password "x" '
assert_blocks_only_rendered "a line that blocks only at the end of an evidence block" 'password ab'

fixture_tree::build t --git --plugins --label eval-upload-scan || exit 2
run_check "$t"
assert_eq "a tree with no tracked eval file exits 2" "$RC" "2"

run_check "$TMP/absent"
assert_eq "a root git cannot read exits 2" "$RC" "2"
assert_contains "a root git cannot read is reported on stderr" "$ERR" "cannot list the tracked files"

assert_usage_error() {
  local name="$1"
  shift
  RC=0
  bash "$SCRIPT" "$@" >"$TMP/out" 2>"$TMP/err" || RC=$?
  assert_eq "$name exits 2" "$RC" "2"
  assert_contains "$name prints usage on stderr" "$(cat "$TMP/err")" "usage:"
}
assert_usage_error "an unknown flag" --unknown
assert_usage_error "an extra trailing argument" --check --extra
assert_usage_error "an explicit empty argument" ""

test_harness::report
