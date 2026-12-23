#!/usr/bin/env bash
# test-scope: scripts/check-git-hook-time-budget.sh scripts/git-hook-time-budget-test-fixtures.sh
set -uo pipefail
unset GITHUB_ACTIONS GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=git-hook-time-budget-test-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/git-hook-time-budget-test-fixtures.sh" || exit 2

r="$TMP/standards-remote"
std_dir="$TMP/std-cache"
make_standards_root "$r" "$std_dir"
git clone -q --depth 1 "file://$r" "$TMP/shallow" || exit 2
in_other_repo() {
  mkdir -p "$TMP/other-repo"
  out="$(cd "$TMP/other-repo" && unset STANDARDS_DIR && env GITHUB_ACTIONS=true bash "$SCRIPT" --root "$TMP/shallow" --standards ../std-cache --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --runs 1 --budget-ms $((800 * x)) 2>&1)"
  rc=$?
}
in_other_repo
if ((rc == 0)) && [[ "$out" == *"standards-format-shell"*"standards-pre-push-content"* && "$out" != *"commit-entry"* ]]; then
  ok "--standards times what lefthook.yml loads from the given tree, and no plugin entry, from another directory and a shallow clone"
else
  fail "--standards should pass and time only the loaded entries (rc=$rc): $out"
fi
for entry in standards-format-shell standards-format-js; do
  printf '%s\n' '#!/bin/sh' "sleep $x" >"$std_dir/.lefthook/pre-commit/$entry.sh"
  in_other_repo
  if ((rc == 1)) && [[ "$out" == *"FAIL: "*"$entry"*"Not a fix: "* ]]; then
    ok "--standards fails on a slow $entry, which this root $([[ "$entry" == *-js ]] && echo excludes || echo runs)"
  else
    fail "--standards should fail naming $entry (rc=$rc): $out"
  fi
  printf '%s\n' '#!/bin/sh' 'exit 0' >"$std_dir/.lefthook/pre-commit/$entry.sh"
done
cp "$std_dir/.lefthook/pre-commit/standards-format-js.sh" "$TMP/format-js.sh"
printf '%s\n' '#!/bin/sh' "echo 'standards-format-js: some-checker is not on PATH.' >&2" 'exit 1' >"$std_dir/.lefthook/pre-commit/standards-format-js.sh"
in_other_repo
if ((rc == 1)) && [[ "$out" == *"standards-format-js"*"FAIL: some-checker is not installed on this runner"* ]]; then
  ok "--standards fails when the tool of an entry this root excludes is missing"
else
  fail "--standards should fail naming the excluded entry's missing tool (rc=$rc): $out"
fi
mv "$TMP/format-js.sh" "$std_dir/.lefthook/pre-commit/standards-format-js.sh"
out="$(gate --root "$r" --standards "$TMP/no-such-dir" 2>&1)"
rc=$?
if ((rc == 2)) && [[ "$out" == *"--standards $TMP/no-such-dir: no such directory"* ]]; then
  ok "--standards with a missing directory is a usage error"
else
  fail "--standards with a missing directory should exit 2 (rc=$rc): $out"
fi

test_harness::report
