#!/usr/bin/env bash
# test-scope: scripts/check-git-hook-time-budget.sh scripts/check-git-hook-time-budget-test-fixtures.sh
set -uo pipefail
unset GITHUB_ACTIONS

# shellcheck source=check-git-hook-time-budget-test-fixtures.sh
. "$(dirname "${BASH_SOURCE[0]}")/check-git-hook-time-budget-test-fixtures.sh" || exit 2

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

test_harness::report
