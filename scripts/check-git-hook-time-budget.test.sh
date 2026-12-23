#!/usr/bin/env bash
set -uo pipefail
unset GITHUB_ACTIONS

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SELF_DIR/check-git-hook-time-budget.sh"

# shellcheck source=test-git-helpers.sh
. "$SELF_DIR/test-git-helpers.sh" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

gate() { bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 "$@"; }

x=1
case "$(uname -s)" in MINGW* | MSYS* | CYGWIN*) x=10 ;; *) ;; esac

g() { git_test_config "$@"; }

make_root() {
  local r=$1 cfg=plugins/dummy/git-hooks
  mkdir -p "$r/$cfg" "$r/plugins/absent/git-hooks" "$r/.lefthook/pre-commit" "$r/.lefthook/pre-push" "$r/rec"
  printf '%s\n' 'skip_lfs: true' >"$r/lefthook.yml"
  printf '%s\n' 'pre-commit:' '  jobs:' '    - name: commit-entry' '      script: commit-entry.sh' '      runner: sh' \
    'pre-push:' '  jobs:' '    - name: push-entry' '      script: push-entry.sh' '      runner: sh' '      use_stdin: true' >"$r/$cfg/lefthook-remote.yml"
  printf '%s\n' 'pre-commit:' '  jobs:' '    - name: skip-entry' '      script: skip-entry.sh' '      runner: sh' >"$r/plugins/absent/git-hooks/lefthook-remote.yml"
  printf '%s\n' '{"entries": [{"name": "skip", "event": "pre-commit", "tools": ["no-such-tool"]}]}' >"$r/plugins/absent/git-hooks/entries.json"
  printf '%s\n' "$2" >"$r/.lefthook/pre-commit/commit-entry.sh"
  printf '%s\n' "$3" >"$r/.lefthook/pre-push/push-entry.sh"
  # shellcheck disable=SC2016
  printf '%s\n' 'case ",$(git config --get checks.skipmissing)," in' \
    '*,no-such-tool,*) echo "SKIPPED: no-such-tool (missing)" >&2 && exit 0 ;;' 'esac' 'sleep 5' >"$r/.lefthook/pre-commit/skip-entry.sh"
  echo rec >"$r/.gitignore"
  printf 'root\n' >"$r/README.md"
  g "$r" init -q -b main && g "$r" add -A && g "$r" commit -q -m base
}

scope_commit() { g "$r" add -A && g "$r" commit -qm "$1" || exit 2; }
probe() {
  local label="$1" expected="$2" base="$3" out rc=0
  out="$(gate --root "$r" --base "$base" --scope-only 2>"$r/.git/probe.log")" || rc=$?
  if [[ "$rc:$out" == "$expected" ]]; then
    ok "$label"
  else
    fail "$label: expected $expected, got $rc:$out: $(cat "$r/.git/probe.log")"
  fi
}
check_change() {
  scope_commit "$1"
  probe "$1" "0:applies=$2" HEAD^1
}

r="$TMP/manifest-scope"
mkdir -p "$r"
g "$r" init -q -b main || exit 2
plugin="$r/plugins/spelling"
asset="$plugin/config/default-typos.toml"
hook="$plugin/git-hooks/lint.sh"
entries="$plugin/git-hooks/entries.json"
manifest="$r/plugins/new/.claude-plugin/plugin.json"
nested="$r/plugins/corrections/evals/stub/.claude-plugin/plugin.json"
mkdir -p "$plugin/config" "$plugin/git-hooks" "$(dirname "$manifest")" "$(dirname "$nested")"
echo 'skip_lfs: true' >"$r/lefthook.yml"
printf '%s\n' 'pre-commit:' '  jobs:' '    - name: lint' '      script: lint.sh' >"$plugin/git-hooks/lefthook-remote.yml"
echo '{"entries":[{"assets":["config/default-typos.toml"]}]}' >"$entries"
echo ':' >"$hook"
echo '# defaults' >"$asset"
scope_commit base

echo '{}' >"$manifest"
check_change 'add a plugin' true
echo '{"version":"2"}' >"$manifest"
check_change 'edit a plugin manifest' false
g "$r" mv plugins/new plugins/renamed || exit 2
check_change 'rename a plugin' true
g "$r" rm -q plugins/renamed/.claude-plugin/plugin.json || exit 2
check_change 'remove a plugin' true
quoted="$r/plugins/café/.claude-plugin"
mkdir -p "$quoted"
echo '{}' >"$quoted/plugin.json"
check_change 'add a plugin whose name Git normally quotes' true

echo '{}' >"$nested"
check_change 'add a nested fixture manifest' false
echo '{"version":"2"}' >"$nested"
check_change 'edit a nested fixture manifest' false
rm "$nested"
check_change 'remove a nested fixture manifest' false
echo '# changed' >>"$hook"
check_change 'edit a hook script' true
echo '# first' >>"$asset"
check_change 'edit a declared asset outside git-hooks' true
echo '{}' >"$nested"
echo '# second' >>"$asset"
check_change 'a nested fixture sorts before a changed hook asset' true

echo '# example' >"$r/docs.md"
check_change 'documentation only' false
probe 'empty diff' '0:applies=false' HEAD
probe 'unknown base' '2:' missing-ref
other="$(g "$r" commit-tree -m unrelated 'HEAD^{tree}')" || exit 2
probe 'no merge base' '2:' "$other"
mkdir -p "$r/.git/bin"
cat >"$r/.git/bin/git" <<'EOF'
#!/usr/bin/env bash
if [[ " $* " == *" diff "* ]]; then
  if [[ "$DIFF_CASE" == newline ]]; then
    printf 'M\0plugins/spelling/git-hooks/bad\nname.sh\0'
  else
    printf 'M\0README.md\0A\0'
  fi
  exit 0
fi
exec "$REAL_GIT" "$@"
EOF
chmod +x "$r/.git/bin/git"
DIFF_CASE=truncated REAL_GIT="$(command -v git)" PATH="$r/.git/bin:$PATH" probe 'missing path in a diff record' '2:' HEAD
DIFF_CASE=newline REAL_GIT="$(command -v git)" PATH="$r/.git/bin:$PATH" probe 'hook path containing a newline' '0:applies=true' HEAD
printf -v quoted_path '%q' $'plugins/spelling/git-hooks/bad\nname.sh'
if grep -Fq "GIT HOOK TIME BUDGET: $quoted_path changed;" "$r/.git/probe.log"; then
  ok 'the timing log quotes control characters'
else
  fail 'the timing log should show the quoted hook path'
fi
mkdir -p "$r/.git/no-jq"
printf '#!/usr/bin/env bash\nexit 127\n' >"$r/.git/no-jq/jq"
chmod +x "$r/.git/no-jq/jq"
PATH="$r/.git/no-jq:$PATH" probe 'unavailable jq' '2:' HEAD
echo '{' >"$entries"
probe 'unreadable asset declarations' '2:' HEAD
for invalid in null '{}' '"path"' '[null]' '[{}]' '[[]]' '[""]' '["bad\u0000path"]' '["/absolute"]' '["../outside"]'; do
  printf '{"entries":[{"assets":%s}]}\n' "$invalid" >"$entries"
  probe "invalid assets: $invalid" '2:' HEAD
done
echo '{"entries":[{}]}' >"$entries"
probe 'omitted optional assets' '0:applies=false' HEAD
if [[ "${1:-}" == --scope-only ]]; then
  test_harness::report
  exit $?
fi

RECORD_COMMIT="git diff --cached --name-only | wc -l | tr -d ' ' >'$TMP/REC/staged'"
RECORD_PUSH="printf '%s %s\n' \"\$1\" \"\$2\" >'$TMP/REC/args'; cat >'$TMP/REC/stdin'; git rev-parse HEAD HEAD~1 >'$TMP/REC/heads'"

r="$TMP/fast"
make_root "$r" "${RECORD_COMMIT//REC/fast/rec}" "${RECORD_PUSH//REC/fast/rec}"
if out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)"; then
  ok "fast entries pass, with the entry whose tool is missing left out of the total"
else
  fail "fast entries should pass: $out"
fi
if [[ "$out" == *commit-entry*push-entry*"every hook is within its budget"* ]]; then
  ok "the report names each entry"
else
  fail "the report should name each entry: $out"
fi
if [[ "$out" == *"skip-entry"*"skipped: no-such-tool is not installed"* ]]; then
  ok "an entry whose tool is missing is reported as skipped with the tool"
else
  fail "the skipped entry should be named with its tool: $out"
fi
if [[ "$(cat "$r/rec/staged" 2>/dev/null)" == 10 ]]; then
  ok "the pre-commit entry sees a 10-file staged change"
else
  fail "the pre-commit entry should see 10 staged files, saw: $(cat "$r/rec/staged" 2>/dev/null)"
fi
if [[ "$(cat "$r/rec/args" 2>/dev/null)" == "origin https://example.invalid/repo.git" ]]; then
  ok "the pre-push entry gets the remote name and URL"
else
  fail "the pre-push entry args were: $(cat "$r/rec/args" 2>/dev/null)"
fi
mapfile -t heads <"$r/rec/heads" 2>/dev/null
if [[ "${heads[1]:-}" == "$(g "$r" rev-parse HEAD)" && "$(cat "$r/rec/stdin" 2>/dev/null)" == "refs/heads/hook-budget-check ${heads[0]:-none} refs/heads/hook-budget-check 0000000000000000000000000000000000000000" ]]; then
  ok "the pre-push entry reads one commit past HEAD of the real tree, pushed as a new non-default branch"
else
  fail "the pre-push entry stdin lines were: $(cat "$r/rec/stdin" 2>/dev/null); heads: ${heads[*]:-none}"
fi

# shellcheck disable=SC2016
RECORD_RANGE='git diff --name-only "$(git symbolic-ref --short refs/remotes/origin/HEAD)...HEAD" | wc -l | tr -d " " >'"'$TMP/wide/rec/range'"
r="$TMP/linked"
# shellcheck disable=SC2016
make_root "$r" 'touch "${0%/*}/seen-through-link"' ':'
env -u MSYS bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --root "$r" --force --runs 1 >/dev/null 2>&1
if [[ -e "$r/.lefthook/pre-commit/seen-through-link" ]]; then
  ok "a remote entry runs from a link to the real root, not a copy of it, with MSYS unset as on an Actions runner"
else
  fail "the remote entry should run through a link to $r; its write did not land there, so the root was copied"
fi
rm -f "$r/.lefthook/pre-commit/seen-through-link"
env MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' timeout 120 bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --root "$r" --force --runs 1 </dev/null >/dev/null 2>&1
if [[ -e "$r/.lefthook/pre-commit/seen-through-link" ]]; then
  ok "the remote root is still linked when MSYS argument conversion is off (MSYS_NO_PATHCONV=1, MSYS2_ARG_CONV_EXCL='*')"
else
  fail "with MSYS argument conversion off the remote root was not linked, so the entry never ran through it"
fi

r="$TMP/wide"
make_root "$r" ':' "$RECORD_RANGE"
g "$r" update-ref refs/remotes/origin/main HEAD
g "$r" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
mkdir -p "$r/plugins/wide"
for i in $(seq 1 1500); do printf 'file %d\n' "$i" >"$r/plugins/wide/f$i.txt"; done
g "$r" add -A
g "$r" commit -q -m "a 1500-file change past origin/main"
gate --root "$r" --force --runs 1 >/dev/null 2>&1
if [[ "$(cat "$r/rec/range" 2>/dev/null)" == 10 ]]; then
  ok "a 1500-file change past origin/main still gives the pre-push entry only the fixture commit's 10 files"
else
  fail "the pre-push range should hold the one fixture file whatever the change's size, held: $(cat "$r/rec/range" 2>/dev/null)"
fi

r="$TMP/branchchecks"
make_root "$r" ':' "${RECORD_RANGE//wide/branchchecks}
printf '%s\\n' \"\$PRE_PUSH_BRANCH_CHECKS_DEADLINE_MS\" >'$r/rec/deadline'"
mkdir -p "$r/scripts"
printf '%s\n' '#!/usr/bin/env bash' 'default_deadline_ms=1200' 'exit 0' >"$r/scripts/pre-push-branch-checks.sh"
g "$r" add -A
g "$r" commit -q -m "a root with the branch checks script"
gate --root "$r" --force --runs 1 >/dev/null 2>&1
if [[ "$(cat "$r/rec/range" 2>/dev/null)" == 11 ]] && [[ "$(g "$r" diff --name-only)" == "" ]]; then
  ok "where the root has the branch checks script, the fixture commit also changes it, so the push runs every whole-branch check"
else
  fail "the fixture commit should add scripts/pre-push-branch-checks.sh to the 10 fixture files and leave the root untouched, held: $(cat "$r/rec/range" 2>/dev/null)"
fi
if [[ "$(cat "$r/rec/deadline" 2>/dev/null)" == 1200 ]]; then
  ok "the gate gives the branch checks that script's own default deadline, scaled by the push ratio"
else
  fail "at ratio 1 the deadline should be the script's default_deadline_ms of 1200, held: $(cat "$r/rec/deadline" 2>/dev/null)"
fi
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$r/scripts/pre-push-branch-checks.sh"
g "$r" commit -q -am "the branch checks script without its deadline line"
out="$(gate --root "$r" --force --runs 1 2>&1)"
rc=$?
if ((rc == 2)) && [[ "$out" == *"has no default_deadline_ms=<ms> line"* ]]; then
  ok "a branch checks script with no default deadline line stops the gate instead of judging against the budget"
else
  fail "the gate should exit 2 when HEAD's branch checks script has no default_deadline_ms line (exit $rc): $out"
fi

r="$TMP/overline"
printf '%s\n' 'self=pre-push-branch-checks.sh checks_ran=1 started=1 budget_ms=1500 budget_text="the 1500 ms deadline" parallel_started=""' \
  "$(sed -n '/^since_ms() /p; /^report_time() {$/,/^}$/p' "$SELF_DIR/pre-push-branch-checks.sh")" report_time >"$TMP/overline.sh"
overline="$(bash "$TMP/overline.sh" 2>&1)"
for code in 1 127; do
  make_root "$r-$code" ':' "echo \"$overline\" >&2
echo 'push-entry: the real failure' >&2
exit $code"
  out="$(gate --root "$r-$code" --force --runs 1 2>&1)"
  if [[ "$overline" == "pre-push-branch-checks.sh: "*" ms, over the 1500 ms deadline"* && "$out" == *"push-entry: the real failure"* && "$out" != *"pre-push-branch-checks.sh: "* ]]; then
    ok "the log excerpt of an entry that exits $code leaves out the branch checks' own over-time line, which the gate's lower deadline sets off"
  else
    fail "the excerpt of an entry that exits $code should show its failure without the branch checks' over-time line ($overline): $out"
  fi
done

r="$TMP/ownroot"
make_root "$r" ':' ':'
mkdir -p "$r/scripts"
printf '%s\n' 'pre-push:' '  jobs:' '    - name: own-root' '      run: scripts/pp.sh {1}' >>"$r/lefthook.yml"
# shellcheck disable=SC2016
printf '%s\n' '#!/usr/bin/env bash' 'cd "$(dirname "$0")/.." || exit 2' "${RECORD_RANGE//wide/ownroot}" >"$r/scripts/pp.sh"
chmod +x "$r/scripts/pp.sh"
g "$r" add -A
g "$r" commit -q -m "a run: entry that checks the tree holding its script"
g "$r" update-ref refs/remotes/origin/main HEAD
g "$r" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
mkdir -p "$r/plugins/wide"
for i in $(seq 1 1500); do printf 'file %d\n' "$i" >"$r/plugins/wide/f$i.txt"; done
g "$r" add -A
g "$r" commit -q -m "a 1500-file change past origin/main"
gate --root "$r" --force --runs 1 >/dev/null 2>&1
if [[ "$(cat "$r/rec/range" 2>/dev/null)" == 10 ]]; then
  ok "a run: entry whose script checks its own tree runs from the push clone, so it sees only the fixture commit's 10 files"
else
  fail "the run: entry should check the push clone's 10-file fixture range, not the real checkout's change, held: $(cat "$r/rec/range" 2>/dev/null)"
fi

excluded_case() {
  local r="$TMP/excluded-$1" what=$2 slow=$3
  shift 3
  make_root "$r" "${slow_commit:-:}" ':'
  mkdir -p "$r/plugins/grouped/git-hooks"
  printf '%s\n' 'pre-commit:' '  jobs:' '    - name: grouped' '      group:' '        piped: true' '        jobs:' \
    '          - name: grouped-fast' '            script: grouped-fast.sh' '            runner: sh' \
    '          - name: grouped-slow' '            script: grouped-slow.sh' '            runner: sh' >"$r/plugins/grouped/git-hooks/lefthook-remote.yml"
  printf '%s\n' ':' >"$r/.lefthook/pre-commit/grouped-fast.sh"
  printf '%s\n' "${slow_group:-:}" >"$r/.lefthook/pre-commit/grouped-slow.sh"
  printf '%s\n' 'pre-commit:' "$@" >>"$r/lefthook.yml"
  mkdir -p "$r/scripts"
  printf '%s\n' '# known' "$slow linux 120" "$slow windows 120" >"$r/scripts/git-hook-over-budget.txt"
  g "$r" add -A && g "$r" commit -q -m "exclude the slow entry"
  if out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)" &&
    [[ "$out" == *"$slow"*"outside the total: lefthook.yml exclude_tags skips it here"* ]]; then
    ok "$what"
  else
    fail "$what: $out"
  fi
}
slow_commit='sleep 5' excluded_case block "a slow entry listed under exclude_tags, with a trailing comment, runs outside the total" \
  commit-entry '  exclude_tags:' '    - commit-entry  # CI only'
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

r="$TMP/excluded-block"
over="$r/scripts/git-hook-over-budget.txt"
printf '%s\n' 'commit-entry linux 400' 'commit-entry windows 400' >"$over"
out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"FAIL: commit-entry alone took"*"the repositories that load it"*"Fix: "*"Not a fix: "* ]]; then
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

r="$TMP/sized"
# shellcheck disable=SC2016
make_root "$r" 'if [ "$(git show :src/one.sh | wc -l)" -gt 300 ]; then sleep 5; fi' ':'
if gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) >/dev/null 2>&1; then
  ok "an entry that is fast on small files passes at the default test size"
else
  fail "the size-dependent entry should pass on 120-line files"
fi
out="$(gate --root "$r" --force --runs 1 --budget-ms $((400 * x)) --sizes "120 400" 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"10 staged files of 400 lines each"*"FAIL: pre-commit took"* ]]; then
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
if [[ "$out" == *"FAIL: pre-commit took"*"over its scaled budget of 0.200 s"*"slowest entry: commit-entry at "*"(.lefthook/pre-commit/commit-entry.sh). Fix: "*"Not a fix: a row in scripts/git-hook-budget-exempt.txt"* ]]; then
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

# shellcheck disable=SC2016
WHOLE_TREE='git ls-files | while read -r f; do git hash-object "$f" >/dev/null; done'
r="$TMP/small"
make_root "$r" ':' "$WHOLE_TREE"
small="$(bash "$SCRIPT" --sizes 120 --root "$r" --force --runs 1 --budget-ms $((300 * x)) 2>&1)"
small_rc=$?
r="$TMP/big"
make_root "$r" ':' "$WHOLE_TREE"
mkdir -p "$r/plugins/bulk"
for i in $(seq 1 1500); do printf 'file %d\n' "$i" >"$r/plugins/bulk/f$i.txt"; done
g "$r" add -A
g "$r" commit -q -m "a bigger repository"
big="$(bash "$SCRIPT" --sizes 120 --root "$r" --force --runs 1 --budget-ms $((300 * x)) 2>&1)"
big_rc=$?
ref_small="$(sed -n 's/^reference workload: \([0-9]*\) ms.*/\1/p' <<<"$small")"
ref_big="$(sed -n 's/^reference workload: \([0-9]*\) ms.*/\1/p' <<<"$big")"
if [[ $small_rc -eq 0 && $big_rc -eq 1 && "$big" == *"FAIL: pre-push took"* ]]; then
  ok "a whole-tree pre-push entry passes on a small repository and fails on one with 1500 more files"
else
  fail "expected small to pass and big to fail (small rc $small_rc, big rc $big_rc): $small // $big"
fi
if [[ -n "$ref_small" && -n "$ref_big" ]] && ((ref_big * 2 > ref_small && ref_small * 2 > ref_big)); then
  ok "the reference stays flat as the repository grows (${ref_small} ms, then ${ref_big} ms)"
else
  fail "the reference should not grow with the repository: ${ref_small:-none} ms, then ${ref_big:-none} ms"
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

r="$TMP/scoped"
make_root "$r" "touch '$TMP/scoped/rec/ran'" ':'
printf 'more\n' >>"$r/README.md"
g "$r" commit -q -am docs
out="$(gate --root "$r" --base HEAD~1 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"not applicable"* && ! -e "$r/rec/ran" ]]; then
  ok "a change outside the hook surface is not applicable and runs no entry"
else
  fail "expected not applicable with no entry run (rc $rc): $out"
fi
printf '# touched\n' >>"$r/lefthook.yml"
g "$r" commit -q -am hooks
out="$(gate --root "$r" --base HEAD~1 --runs 1 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"lefthook.yml changed"* && -e "$r/rec/ran" ]]; then
  ok "a change to lefthook.yml times the entries"
else
  fail "expected the entries to run after a lefthook.yml change (rc $rc): $out"
fi
out="$(gate --root "$r" --base HEAD~1 --scope-only 2>/dev/null)"
if [[ "$out" == applies=true ]]; then
  ok "--scope-only prints only applies=true when the change touches a hook config"
else
  fail "--scope-only should print applies=true after a lefthook.yml change, got: $out"
fi
out="$(gate --root "$r" --base HEAD --scope-only 2>/dev/null)"
if [[ "$out" == applies=false ]]; then
  ok "--scope-only prints only applies=false when the change touches no hook surface"
else
  fail "--scope-only should print applies=false on an empty change, got: $out"
fi

r="$TMP/runscope"
make_root "$r" ':' ':'
mkdir -p "$r/scripts/lib"
printf '%s\n' 'pre-push:' '  jobs:' '    - name: local-push' '      run: scripts/pp.sh {1}' >>"$r/lefthook.yml"
# shellcheck disable=SC2016
printf '%s\n' '#!/usr/bin/env bash' 'SCRIPT_DIR="$(dirname "$0")"' '. "$SCRIPT_DIR/lib/helper.sh"' 'gate="$SCRIPT_DIR/check-x.sh"' '"$gate"' '# see scripts/other.sh' 'echo "run scripts/other.sh" >&2' 'true # scripts/other.sh' >"$r/scripts/pp.sh"
printf '%s\n' 'helper() { :; }' >"$r/scripts/lib/helper.sh"
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$r/scripts/check-x.sh"
printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$r/scripts/other.sh"
g "$r" add -A
g "$r" commit -q -m "a local pre-push run entry"
printf '%s\n' 'exit 0' >>"$r/scripts/check-x.sh"
g "$r" commit -q -am "touch only the script the entry calls"
out="$(gate --root "$r" --base HEAD~1 --scope-only 2>/dev/null)"
if [[ "$out" == applies=true ]]; then
  ok "a change to a script a lefthook.yml run: entry calls makes the gate apply"
else
  fail "--scope-only should print applies=true after scripts/check-x.sh changed, got: $out"
fi
printf '%s\n' 'helper2() { :; }' >>"$r/scripts/lib/helper.sh"
g "$r" commit -q -am "touch only the file the entry sources"
out="$(gate --root "$r" --base HEAD~1 --scope-only 2>/dev/null)"
if [[ "$out" == applies=true ]]; then
  ok "a change to a file a lefthook.yml run: entry sources makes the gate apply"
else
  fail "--scope-only should print applies=true after scripts/lib/helper.sh changed, got: $out"
fi
printf '%s\n' 'exit 0' >>"$r/scripts/other.sh"
g "$r" commit -q -am "touch an unrelated script"
out="$(gate --root "$r" --base HEAD~1 --scope-only 2>/dev/null)"
if [[ "$out" == applies=false ]]; then
  ok "a change to a script no entry reaches leaves the gate not applicable"
else
  fail "--scope-only should print applies=false after scripts/other.sh changed, got: $out"
fi
for mode in --scope-only --runs; do
  args=("$mode")
  [[ "$mode" == --runs ]] && args+=(1)
  out="$(gate --root "$r" --base no-such-ref "${args[@]}" 2>/dev/null)"
  rc=$?
  if [[ $rc -eq 2 && "$out" != *applies=false* ]]; then
    ok "a --base that is not a commit exits 2 ($mode), so the workflow's fallback times the hooks"
  else
    fail "--base no-such-ref ($mode) should exit 2 with no applies=false, got rc $rc: $out"
  fi
done

r="$TMP/standards-remote"
std_dir="$TMP/std-cache"
mkdir -p "$std_dir/components/lefthook" "$std_dir/.lefthook/pre-commit" "$std_dir/.lefthook/pre-push"
cat >"$std_dir/components/lefthook/format-grouped.yaml" <<'YAML'
pre-commit:
  jobs:
    - name: standards-format
      tags:
        - format
      group:
        parallel: true
        jobs:
          - name: standards-format-shell
            script: standards-format-shell.sh
            runner: sh
            args: "{staged_files}"
            glob:
              - "*.sh"
              - "**/*.sh"
          - name: standards-format-js
            script: standards-format-js.sh
            runner: sh
            args: "{staged_files}"
            glob:
              - "*.js"
              - "**/*.js"
YAML
cat >"$std_dir/components/lefthook/guardrails.yaml" <<'YAML'
pre-push:
  jobs:
    - name: standards-pre-push-content
      script: standards-pre-push-content.sh
      runner: sh
      use_stdin: true
YAML
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'case "$0" in */info/lefthook-remotes/*) ;; *) exit 0 ;; esac' '[ "$#" -gt 0 ] || exit 1' 'exit 0' >"$std_dir/.lefthook/pre-commit/standards-format-shell.sh"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'case "$0" in */info/lefthook-remotes/*) ;; *) exit 0 ;; esac' 'sleep 5' >"$std_dir/.lefthook/pre-commit/standards-format-js.sh"
# shellcheck disable=SC2016
printf '%s\n' '#!/bin/sh' 'case "$0" in */info/lefthook-remotes/*) ;; *) exit 0 ;; esac' 'exit 0' >"$std_dir/.lefthook/pre-push/standards-pre-push-content.sh"
chmod +x "$std_dir/.lefthook/pre-commit/"*.sh "$std_dir/.lefthook/pre-push/"*.sh
make_root "$r" 'sleep 0.1' ':'
cat >"$r/lefthook.yml" <<'YAML'
skip_lfs: true
remotes:
  - git_url: https://github.com/melodic-software/standards
    ref: main
    configs:
      - components/lefthook/format-grouped.yaml
      - components/lefthook/guardrails.yaml
pre-commit:
  piped: true
  exclude_tags:
    - standards-format-js
YAML
g "$r" add -A && g "$r" commit -q -m "use standards remote"
out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"group standards-format (parallel):"* && "$out" == *"standards-format-shell"* && "$out" == *"standards-format-js"*"outside the total: lefthook.yml exclude_tags skips it here"* && "$out" == *"standards-pre-push-content"* && "$out" == *"outside the total: shipped plugin hook (not loaded by root lefthook.yml)"* ]]; then
  ok "cached standards remote hooks are timed with parallel groups, {staged_files} globs, and exclude_tags while shipped plugin hooks stay outside root total"
else
  fail "cached standards remote timing unexpected (rc=$rc): $out"
fi

out="$(STANDARDS_DIR="" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"WARNING: lefthook.yml loads hooks from a remote"*"format-grouped.yaml components/lefthook/guardrails.yaml"* && "$out" == *"commit-entry"* && "$out" != *"shipped plugin hook (not loaded by root lefthook.yml)"* && "$out" != *"no entry ran"* ]]; then
  ok "when standards cache is absent locally, the gate warns and shipped plugin hooks stay in the budget total instead of timing zero entries"
else
  fail "absent standards cache should keep shipped plugin hooks in total (rc=$rc): $out"
fi
mkdir -p "$r/scripts"
printf '%s\n' '# run in CI' 'commit-entry' >"$r/scripts/plugin-hook-ci-jobs.txt"
out="$(STANDARDS_DIR="" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
if [[ "$out" == *"commit-entry"*"outside the total: shipped plugin hook (not loaded by root lefthook.yml)"* ]]; then
  ok "with no standards cache, a plugin entry scripts/plugin-hook-ci-jobs.txt names stays outside the total"
else
  fail "the listed plugin entry should stay outside the total: $out"
fi
rm -r "$r/scripts"

printf '%s\n' '#!/bin/sh' 'exit 0' >"$std_dir/.lefthook/pre-commit/standards-format-js.sh"
ci_gate() {
  out="$(env GITHUB_ACTIONS=true bash "$SCRIPT" --sizes 120 --ref-ms 1000 --ref-host-ms 1000 --runs 1 --budget-ms $((800 * x)) "$@" 2>&1)"
  rc=$?
}
STANDARDS_DIR="$std_dir" ci_gate --root "$r" --force
if ((rc == 0)) && [[ "$out" == *"standards-format-shell"*"every hook is within its budget"* && "$out" != *FAIL* ]]; then
  ok "in CI the gate passes when every remote config is found and every tool is there"
else
  fail "the CI run with a standards checkout should pass (rc=$rc): $out"
fi
STANDARDS_DIR="" ci_gate --root "$r" --force
if ((rc == 2)) && [[ "$out" == *"FAIL: lefthook.yml loads hooks from a remote"*"not found in any standards checkout: components/lefthook/format-grouped.yaml"*"Fix: "*"Not a fix: "* ]]; then
  ok "in CI a missing standards checkout stops the gate"
else
  fail "a missing standards checkout should exit 2 in CI (rc=$rc): $out"
fi
mv "$std_dir/components/lefthook/guardrails.yaml" "$TMP/moved-guardrails.yaml"
STANDARDS_DIR="$std_dir" ci_gate --root "$r" --force
if ((rc == 2)) && [[ "$out" == *"FAIL: lefthook.yml loads hooks from a remote"*"not found in $std_dir: components/lefthook/guardrails.yaml."*"Fix: "*"Not a fix: "* ]]; then
  ok "in CI a remote config the standards checkout does not have stops the gate"
else
  fail "a remote config missing from the checkout should exit 2 in CI (rc=$rc): $out"
fi
out="$(STANDARDS_DIR="$std_dir" GITHUB_ACTIONS=true gate --root "$r" --force --scope-only 2>/dev/null)"
if [[ "$out" == applies=true ]]; then
  ok "--scope-only does not need the remote configs"
else
  fail "--scope-only should print applies=true with a remote config missing, got: $out"
fi
out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"WARNING: lefthook.yml loads hooks from a remote"*"components/lefthook/guardrails.yaml"* ]]; then
  ok "locally the same missing config is a warning"
else
  fail "a remote config missing locally should only warn (rc=$rc): $out"
fi
mv "$TMP/moved-guardrails.yaml" "$std_dir/components/lefthook/guardrails.yaml"

cat >"$std_dir/.lefthook/pre-commit/standards-format-shell.sh" <<'SH'
#!/bin/sh
echo 'standards-format-shell: some-checker (or sc / sc-windows-amd64) is not on PATH. Install it: https://example.invalid' >&2
exit 1
SH
STANDARDS_DIR="$std_dir" ci_gate --root "$r" --force
if ((rc == 1)) && [[ "$out" == *"standards-format-shell"*"FAIL: some-checker is not installed on this runner"* ]]; then
  ok "in CI a standards entry that exits non-zero because its tool is not on PATH fails with the tool's name"
else
  fail "the missing tool should fail the gate in CI (rc=$rc): $out"
fi
out="$(STANDARDS_DIR="$std_dir" gate --root "$r" --force --runs 1 --budget-ms $((800 * x)) 2>&1)"
rc=$?
if ((rc == 0)) && [[ "$out" == *"skipped: some-checker is not installed"* ]]; then
  ok "locally the same missing tool is reported as skipped"
else
  fail "a missing tool should only be reported locally (rc=$rc): $out"
fi

printf '%s\n' '#!/bin/sh' 'exit 0' >"$std_dir/.lefthook/pre-commit/standards-format-shell.sh"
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
out="$(gate --root "$r" --standards "$TMP/no-such-dir" 2>&1)"
rc=$?
if ((rc == 2)) && [[ "$out" == *"--standards $TMP/no-such-dir: no such directory"* ]]; then
  ok "--standards with a missing directory is a usage error"
else
  fail "--standards with a missing directory should exit 2 (rc=$rc): $out"
fi

test_harness::report
