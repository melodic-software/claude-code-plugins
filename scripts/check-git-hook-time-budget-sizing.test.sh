#!/usr/bin/env bash
# test-scope: scripts/check-git-hook-time-budget.sh scripts/git-hook-time-budget-test-fixtures.sh
set -uo pipefail
unset GITHUB_ACTIONS

# shellcheck source=git-hook-time-budget-test-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/git-hook-time-budget-test-fixtures.sh" || exit 2

r="$TMP/sized"
make_root "$r" 'if [ "$(git show :src/one.sh | wc -l)" -gt 300 ]; then sleep 5; fi' ':'
printf -v want 'scaled budget %d.%03d s' $((FIXTURE_BUDGET_MS / 1000)) $((FIXTURE_BUDGET_MS % 1000))
out="$(gate --root "$r" --force --runs 1 2>&1)"
if [[ "$out" == *"$want"* ]]; then
  ok "without --budget-ms the gate judges by the budget of the standards checkout"
else
  fail "the gate should print '$want': $out"
fi
out="$(STANDARDS_DIR="" gate --root "$r" --force --runs 1 2>&1)"
rc=$?
if ((rc == 2)) && [[ "$out" == *"no standards checkout has components/check-defaults/git-hook-budget.sh"*"Fix: "* ]]; then
  ok "without a budget the gate stops and names the fix"
else
  fail "a gate with no budget should exit 2 (exit $rc): $out"
fi
if gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) >/dev/null 2>&1; then
  ok "an entry that is fast on small files passes at the default test size"
else
  fail "the size-dependent entry should pass on 120-line files"
fi
out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) --sizes "120 400" 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"staged fixture files of 400 lines each"*"FAIL: pre-commit took"* ]]; then
  ok "a hook that fits on small files but not on large ones fails on its largest size"
else
  fail "the 400-line size should fail the hook (exit $rc): $out"
fi

r="$TMP/slow"
make_root "$r" 'sleep 0.6' ':'
out="$(gate --root "$r" --force --runs 1 --budget-ms 200 2>&1)"
rc=$?
if ((rc == 1)); then
  ok "an over-budget hook exits 1"
else
  fail "an over-budget hook should exit 1, got $rc: $out"
fi
if [[ "$out" == *"FAIL: pre-commit took"*"over its scaled budget of 0.200 s"*"slowest entry: commit-entry at "*"(.lefthook/pre-commit/commit-entry.sh). Fix: "*"Not a fix: a name in lefthook.yml exclude_tags, a row in scripts/git-hook-budget-exempt.txt"* ]]; then
  ok "the failure names the hook, its time and budget, its slowest entry with its file, the fix and what is not a fix"
else
  fail "the failure should name pre-commit and commit-entry: $out"
fi
if [[ "$out" != *"FAIL: pre-push"* ]]; then
  ok "the hook within budget does not fail"
else
  fail "pre-push should stay within budget: $out"
fi

r="$TMP/scaled"
make_root "$r" "sleep $((6 * x))e-1" ':'
out="$(bash "$SCRIPT" --sizes 120 --root "$r" --force --runs 1 --budget-ms $((500 * x)) --ref-ms 2000 --ref-host-ms 1000 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"ratio 2.00; scaled budget ${x}.000 s"* ]]; then
  ok "a runner twice as slow as the reference host doubles the budget, so 0.6 s passes a 0.5 s budget"
else
  fail "expected ratio 2.00 to scale 0.5 s to 1.000 s and pass (rc $rc): $out"
fi

r="$TMP/slowpush"
make_root "$r" ':' 'sleep 0.6'
out="$(gate --root "$r" --force --runs 1 --budget-ms 500 2>&1)"
rc=$?
if [[ $rc -eq 1 && "$out" == *"FAIL: pre-push took"*"slowest entry: push-entry"* ]]; then
  ok "a slower pre-push entry fails its scaled budget"
else
  fail "expected the 0.6 s pre-push entry to fail a 0.5 s budget (rc $rc): $out"
fi

r="$TMP/leftci"
make_root "$r" ':' 'echo "changelog-fragments: origin/main is not fetched; fragment checks left to CI." >&2'
rm -r "$r/plugins/absent"
g "$r" commit -q -am "no absent tool"
out="$(env GITHUB_ACTIONS=true bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --root "$r" --force --runs 1 2>&1)"
rc=$?
if [[ $rc -eq 1 && "$out" == *"FAIL: push-entry did not run every check on the pushed range"* ]]; then
  ok "in CI a pre-push entry that leaves a check to CI fails the gate"
else
  fail "expected exit 1 for a skipped pre-push check under GITHUB_ACTIONS=true (rc $rc): $out"
fi
r="$TMP/winonly"
make_root "$r" ':' 'echo "pre-push-branch-checks.sh: on Windows the pre-push checks are left to CI (Check Plugins and Check Catalog run them)." >&2'
rm -r "$r/plugins/absent"
g "$r" commit -q -am "no absent tool"
out="$(env GITHUB_ACTIONS=true bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --root "$r" --force --runs 1 2>&1)"
rc=$?
want=1
((x == 1)) || want=0
if [[ $rc -eq $want ]]; then
  ok "in CI branch-checks' Windows left-to-CI line passes on Windows only, exit $rc"
else
  fail "expected exit $want for branch-checks' Windows left-to-CI line under GITHUB_ACTIONS=true (rc $rc): $out"
fi

r="$TMP/lookalike"
make_root "$r" ':' 'echo "other-check: on Windows only the quick scan runs; the full scan is left to CI." >&2'
rm -r "$r/plugins/absent"
g "$r" commit -q -am "no absent tool"
out="$(env GITHUB_ACTIONS=true bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --root "$r" --force --runs 1 2>&1)"
rc=$?
if [[ $rc -eq 1 && "$out" == *"FAIL: push-entry did not run every check"* ]]; then
  ok "in CI another entry's 'on Windows only ... left to CI' line still fails the gate"
else
  fail "expected exit 1 for a look-alike Windows-only line from another entry (rc $rc): $out"
fi

r="$TMP/leftci"
out="$(gate --root "$r" --force --runs 1 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"WARNING: push-entry did not run every check"* ]]; then
  ok "locally the same skip is a warning"
else
  fail "expected a local warning and exit 0 (rc $rc): $out"
fi

r="$TMP/piped"
make_root "$r" ':' ':'
printf '%s\n' 'pre-commit:' '  jobs:' '    - name: pair' '      group:' '        piped: true' '        jobs:' \
  '          - name: pair-format' '            script: pair-format.sh' '            runner: sh' \
  '          - name: pair-lint' '            script: pair-lint.sh' '            runner: sh' >"$r/plugins/dummy/git-hooks/pair.yml"
printf '%s\n' 'echo formatted >>src/one.sh && git add src/one.sh' >"$r/.lefthook/pre-commit/pair-format.sh"
printf '%s\n' "grep -q formatted src/one.sh || sleep $((x + 1))" >"$r/.lefthook/pre-commit/pair-lint.sh"
g "$r" add -A
g "$r" commit -q -m "a piped pair"
out="$(gate --root "$r" --force --runs 1 --budget-ms $((500 * x)) 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"group pair (piped):"*"pair-format"*"pair-lint"*"group pair total"* ]]; then
  ok "a piped group runs its members in order on one staged state, so the lint that reuses the format's work stays fast"
else
  fail "expected the piped pair to pass a 0.5 s budget with its lint after its format (rc $rc): $out"
fi

r="$TMP/ci"
make_root "$r" ':' ':'
out="$(env GITHUB_ACTIONS=true bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --root "$r" --force --runs 1 2>&1)"
rc=$?
if [[ $rc -eq 1 && "$out" == *"skip-entry"*"FAIL: no-such-tool is not installed on this runner"*"Fix: install it"* ]]; then
  ok "in CI an entry whose tool is missing fails the gate with the tool's name"
else
  fail "expected exit 1 naming no-such-tool under GITHUB_ACTIONS=true (rc $rc): $out"
fi

r="$TMP/runnerless"
make_root "$r" ':' ':'
printf '%s\n' 'pre-commit:' '  jobs:' '    - name: runnerless-entry' '      run: sleep 1' >"$r/plugins/dummy/git-hooks/extra.yml"
g "$r" add -A
g "$r" commit -q -m runnerless
out="$(gate --root "$r" --force --runs 1 --budget-ms 500 2>&1)"
rc=$?
if [[ $rc -eq 1 && "$out" == *"FAIL: pre-commit took"*"slowest entry: runnerless-entry"* ]]; then
  ok "a runner-less run: entry is timed, so a 1 s sleep fails a 0.5 s budget"
else
  fail "expected the runner-less sleep 1 to fail the 0.5 s budget (rc $rc): $out"
fi

r="$TMP/slow-once"
make_root "$r" "[ -e '$TMP/slowed' ] || { : >'$TMP/slowed'; sleep 5; }" ':'
if out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)" &&
  [[ "$out" == *"counted entries timed again"*"commit-entry timed again: "* && "$out" != *FAIL:* ]]; then
  ok "a total over budget from one slow reading passes when the counted entries are timed again"
else
  fail "a total slow only the first time should pass on the second timing: $out"
fi

r="$TMP/slow"
mkdir -p "$TMP/with spaces"
out="$(TMPDIR="$TMP/with spaces" gate --root "$r" --force --runs 1 --budget-ms 200 2>&1)"
rc=$?
if [[ $rc -eq 1 && "$out" == *"commit-entry timed again: "*"FAIL: pre-commit took"* && "$out" != *"paste:"* ]]; then
  ok "an over-budget hook still fails when timed again under a TMPDIR with spaces"
else
  fail "a slow hook should fail its retry when TMPDIR has spaces (exit $rc): $out"
fi

r="$TMP/nostart"
make_root "$r" ':' ':'
rm "$r/.lefthook/pre-commit/commit-entry.sh"
g "$r" commit -q -am "drop the entry script"
out="$(gate --root "$r" --force --runs 1 2>&1)"
rc=$?
if [[ $rc -eq 1 && "$out" == *"FAIL: commit-entry could not start"* ]]; then
  ok "an entry whose script is missing fails the gate instead of passing silently"
else
  fail "expected exit 1 naming commit-entry as unable to start (rc $rc): $out"
fi

r="$TMP/old-tool"
make_root "$r" "echo \"unrecognized option '--rcfile'\" >&2; exit 123" ':'
out="$(gate --root "$r" --force --runs 1 2>&1)"
rc=$?
if [[ $rc -eq 1 && "$out" == *"FAIL: commit-entry ran a tool that refused an option (exit 123: unrecognized option '--rcfile')"*"Fix: "*"Not a fix: "* ]]; then
  ok "an entry whose tool is too old for its options fails the gate instead of only warning"
else
  fail "expected exit 1 naming the option that commit-entry's tool refused (rc $rc): $out"
fi

test_harness::report
