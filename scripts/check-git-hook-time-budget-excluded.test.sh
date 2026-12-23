#!/usr/bin/env bash
# test-scope: scripts/check-git-hook-time-budget.sh scripts/check-git-hook-time-budget-test-fixtures.sh
set -uo pipefail
unset GITHUB_ACTIONS

# shellcheck source=check-git-hook-time-budget-test-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/check-git-hook-time-budget-test-fixtures.sh" || exit 2

slow_commit='sleep 5' excluded_case flow "a slow entry in a flow-style exclude_tags list runs outside the total" \
  commit-entry '  exclude_tags: [other, "commit-entry"]'
slow_group='sleep 5' excluded_case group "a group excluded by its name runs outside the total" \
  grouped-slow '  exclude_tags:' '    - grouped'
slow_group='sleep 5' excluded_case member "one excluded member of a piped group runs outside the total" \
  grouped-slow '  exclude_tags:' '    - grouped-slow'
if [[ "$out" == *"group grouped total"* ]]; then
  ok "the piped group's other member still counts toward the total"
else
  fail "the group's remaining member should still be timed into the total: $out"
fi

r="$TMP/ps-rules"
make_root "$r" "cp PSScriptAnalyzerSettings.psd1 '$TMP/ps-rules.psd1'" ':'
gate --root "$r" --force --runs 1 >/dev/null 2>&1
if grep -q 'PSAvoidUsingCmdletAliases.*Enable = [$]true' "$TMP/ps-rules.psd1" 2>/dev/null; then
  ok "a root with no analyzer settings still times PowerShell entries with formatting rules on"
else
  fail "the fixture's analyzer settings should turn formatting rules on: $(cat "$TMP/ps-rules.psd1" 2>&1)"
fi

r="$TMP/excluded-ci"
make_root "$r" ':' 'echo "left to CI"; exit 1'
printf '%s\n' 'pre-commit:' '  exclude_tags:' '    - skip-entry' 'pre-push:' '  exclude_tags:' '    - push-entry' >>"$r/lefthook.yml"
g "$r" commit -q -am "exclude the entries that would fail in CI"
if out="$(env GITHUB_ACTIONS=true bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)" && [[ "$out" != *FAIL:* ]]; then
  ok "in CI, an excluded entry whose tool is missing or that exits 1 with 'left to CI' neither fails the hook nor prints FAIL"
else
  fail "excluded entries must not fail the gate in CI or print FAIL: $out"
fi
rm -f "$r/.lefthook/pre-push/push-entry.sh"
out="$(env GITHUB_ACTIONS=true bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL: push-entry could not start (exit 127)"* ]]; then
  ok "an excluded entry whose script is missing still fails the hook, since the plugin's other consumers run it"
else
  fail "a missing excluded script should fail with exit 127 named (exit $rc): $out"
fi

r="$TMP/exempt"
make_root "$r" 'sleep 5' ':'
mkdir -p "$r/scripts"
printf '%s\n' '# exempt from the budget' 'commit-entry' >"$r/scripts/git-hook-budget-exempt.txt"
g "$r" add -A && g "$r" commit -q -m "exempt the slow entry"
if out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)" &&
  [[ "$out" == *"commit-entry"*"outside the total: exempt from the hook budget"* ]]; then
  ok "an entry named in scripts/git-hook-budget-exempt.txt runs outside its hook's total"
else
  fail "the exempt slow entry should stay outside the total: $out"
fi
out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) --sizes "120 200" 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"10 staged files of 120 lines each"*"FAIL: pre-commit took"* ]]; then
  ok "an exempt entry still counts toward its hook's total at every size but the largest"
else
  fail "the exempt entry should count at the smaller size (exit $rc): $out"
fi

test_harness::report
