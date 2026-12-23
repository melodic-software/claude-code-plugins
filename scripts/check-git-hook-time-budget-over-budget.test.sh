#!/usr/bin/env bash
# test-scope: scripts/check-git-hook-time-budget.sh scripts/check-git-hook-time-budget-test-fixtures.sh
set -uo pipefail
unset GITHUB_ACTIONS

# shellcheck source=check-git-hook-time-budget-test-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/check-git-hook-time-budget-test-fixtures.sh" || exit 2

slow_commit='sleep 5' excluded_case block "a slow entry listed under exclude_tags, with a trailing comment, runs outside the total" \
  commit-entry '  exclude_tags:' '    - commit-entry  # CI only'

r="$TMP/excluded-block"
over="$r/scripts/git-hook-over-budget.txt"
printf '%s\n' 'commit-entry linux 400' 'commit-entry windows 400' >"$over"
out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL: commit-entry alone took"*"repositories that pull lefthook-remote.yml"* ]]; then
  ok "a slow plugin entry excluded here fails below the size its over-budget row names"
else
  fail "the excluded entry should fail at 120 lines when its row starts at 400 (exit $rc): $out"
fi
cp "$r/.lefthook/pre-commit/commit-entry.sh" "$TMP/always-slow.sh"
printf '%s\n' "[ -e '$TMP/slow-once' ] || { : >'$TMP/slow-once'; sleep 5; }" >"$r/.lefthook/pre-commit/commit-entry.sh"
if out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)" &&
  [[ "$out" == *"commit-entry"*"timed again below"*"commit-entry timed again: "*"within the"* && "$out" != *FAIL:* ]]; then
  ok "an excluded entry over budget once and within it when timed again passes"
else
  fail "an entry slow only the first time should pass on the second timing: $out"
fi
printf '%s\n' "[ -e '$TMP/crash-once' ] && { echo broke; exit 3; }" ": >'$TMP/crash-once'" 'sleep 5' >"$r/.lefthook/pre-commit/commit-entry.sh"
out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL: commit-entry alone took"*"then exited 3 when timed again"*"| broke"* ]]; then
  ok "an excluded entry over budget once that crashes when timed again fails"
else
  fail "a crash in the second timing should fail, not count as fast (exit $rc): $out"
fi
cp "$TMP/always-slow.sh" "$r/.lefthook/pre-commit/commit-entry.sh"
other=windows
((x == 10)) && other=linux
printf '%s\n' "commit-entry $other 120" >"$over"
out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL: commit-entry alone took"* ]]; then
  ok "an over-budget row for the other platform does not excuse the entry here"
else
  fail "a row for $other should not excuse the entry on this platform (exit $rc): $out"
fi
rm -f "$over"
out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL: commit-entry alone took"* ]]; then
  ok "a slow plugin entry excluded here fails with no over-budget list"
else
  fail "an unlisted slow excluded entry should fail (exit $rc): $out"
fi
printf '%s\n' 'commit-entry mac 120' >"$over"
out="$(gate --root "$r" --force --runs 1 2>&1)"
rc=$?
if ((rc == 2)) && [[ "$out" == *"got: commit-entry mac 120"* ]]; then
  ok "a malformed over-budget row is a setup error that names the row"
else
  fail "a malformed row should exit 2 naming it (exit $rc): $out"
fi

test_harness::report
