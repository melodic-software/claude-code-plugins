#!/usr/bin/env bash
# test-scope: scripts/lib/run-checks-excludes.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=test-harness.sh
. "$SELF_DIR/test-harness.sh" || exit 2
# shellcheck source=../test-git-helpers.sh
. "$SELF_DIR/../test-git-helpers.sh" || exit 2
# shellcheck source=run-checks-excludes.sh
. "$SELF_DIR/run-checks-excludes.sh" || exit 2

tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/repo" || exit 2
git_init_test_repo "$tmp/repo" || exit 2
cd "$tmp/repo" || exit 2

commit_settings() {
  printf '%s\n' "$1" >automation.json
  git_test_config . add automation.json
  git_test_config . commit -q --allow-empty -m settings
}

exclude_setting() {
  jq -cn --arg option "$1" --arg entries "$2" \
    '{checks: {runChecks: {($option): true, ($option + "Exclude"): $entries}}}'
}

list() {
  RC=0
  OUT="$(run_checks_excludes::list "$1" HEAD~1 2>"$tmp/err")" || RC=$?
  ERR="$(cat "$tmp/err")"
}

expect_listed() {
  local name="$1" option="$2" base="$3" head="$4" want="$5"
  commit_settings "$(exclude_setting "$option" "$base")"
  commit_settings "$(exclude_setting "$option" "$head")"
  list "$option"
  if [[ $RC == 0 && "$OUT" == "$want" ]]; then ok "$name"; else bad "$name" "rc=$RC want=$want out=$OUT err=$ERR"; fi
}

for option in machineSpecificPaths commentHygiene; do
  for tree in ':(exclude)a/dir/**' ':(exclude)a/dir/' ':(exclude)a/dir'; do
    expect_listed "$option: an entry under the base entry $tree counts" \
      "$option" "$tree" ':(exclude)a/dir/one.json' ':(exclude)a/dir/one.json'
  done
  expect_listed "$option: an entry beside or above the base tree does not count" \
    "$option" ':(exclude)a/dir/**' ':(exclude)a/dirs/x :(exclude)a/** :(exclude)a/dir/../b' ''
  expect_listed "$option: a base entry with a wildcard inside admits only itself" \
    "$option" ':(exclude)a/*/dir/**' ':(exclude)a/*/dir/one :(exclude)a/*/dir/**' ':(exclude)a/*/dir/**'
done
expect_listed "typos: an entry under a base entry does not count" typos 'a/dir/**' 'a/dir/one.json' ''

commit_settings "$(exclude_setting typos 'a b')"
commit_settings "$(exclude_setting typos 'a b')"
with_crlf="$(
  jq() { command jq "$@" | sed 's/$/\r/'; }
  run_checks_excludes::list typos HEAD~1
)"
if [[ "$with_crlf" == $'a\nb' ]]; then ok "a jq that ends lines with CRLF gives the same entries"; else bad "a jq that ends lines with CRLF gives the same entries" "$(printf '%q' "$with_crlf")"; fi

for broken in '{"checks":' '{"checks": {"runChecks": {"typosExclude": ["a"]}}}'; do
  commit_settings "$broken"
  list typos
  name="settings that cannot be read fail with their place, the fix and what is not one: $broken"
  if [[ $RC == 1 && "$ERR" == *"automation.json at HEAD"*"checks.runChecks.typosExclude"*"Fix: correct the JSON"*"Not a fix:"* ]]; then ok "$name"; else bad "$name" "rc=$RC out=$OUT err=$ERR"; fi
done

test_harness::report
