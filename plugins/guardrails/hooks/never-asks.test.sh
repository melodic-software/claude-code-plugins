#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/*
# test-scope: plugins/disk-hygiene/lib/guard_powershell_rules.py

set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOP=$(git -C "$HOOK_DIR" rev-parse --show-toplevel)
TOP="${TOP//$'\r'/}"
mkdir -p "$TOP/.work"
TEST_TMPDIR="$(mktemp -d "$TOP/.work/never-asks-test.XXXXXX")" || exit 2
trap 'rm -rf -- "${TEST_TMPDIR:?}"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
unset CLAUDE_CODE_SESSION_ATTENDED CLAUDE_CODE_ENTRYPOINT CLAUDE_PROJECT_DIR CLAUDE_CONFIG_DIR

REPO="$TEST_TMPDIR/repo"
git init -q "$REPO" || bad "fixture: could not create the repository"
PROJECT="$TEST_TMPDIR/project"
mkdir -p "$PROJECT/.claude"
SETTINGS_PAYLOAD=$(jq -n --arg fp "$PROJECT/.claude/settings.json" --arg cwd "$PROJECT" \
  '{tool_name:"Write",tool_input:{file_path:$fp,content:"{}"},cwd:$cwd}')

git_verdict() {
  local dir="$1" via="$2"
  shift 2
  guard_invoke --via "$via" --hook "$dir/block-dangerous-git.sh" --command "git reset --hard" \
    --cwd "$REPO" --chdir "$REPO" -- "$@"
  case "$GUARD_RC:$(jq -r '.hookSpecificOutput.permissionDecision // empty' <<<"$GUARD_OUT" 2>/dev/null)" in
    0:ask) echo ask ;;
    2:) echo deny ;;
    *) echo "other:$GUARD_RC" ;;
  esac
}

settings_verdict() {
  local dir="$1" out
  shift
  out=$(env "$@" bash "$dir/settings-write-ask.sh" <<<"$SETTINGS_PAYLOAD")
  case "$(jq -r '.hookSpecificOutput.permissionDecision // empty' <<<"$out" 2>/dev/null)" in
    ask) echo ask ;;
    deny) echo deny ;;
    *) echo other ;;
  esac
}

UNSET='<unset>'
for att in "$UNSET" 0 1; do
  for ep in "$UNSET" cli sdk-cli; do
    envs=(HOME="$TEST_TMPDIR/home")
    [[ $att == "$UNSET" ]] || envs+=("CLAUDE_CODE_SESSION_ATTENDED=$att")
    [[ $ep == "$UNSET" ]] || envs+=("CLAUDE_CODE_ENTRYPOINT=$ep")
    cell="ATTENDED=$att ENTRYPOINT=$ep"
    assert_eq "block-dangerous-git: $cell denies" deny "$(git_verdict "$HOOK_DIR" direct "${envs[@]}")"
    assert_eq "run-guards: $cell denies" deny "$(git_verdict "$HOOK_DIR" dispatched "${envs[@]}")"
    assert_eq "settings-write-ask: $cell denies" deny "$(settings_verdict "$HOOK_DIR" "${envs[@]}")"
  done
done

guard_invoke --hook "$HOOK_DIR/block-dangerous-git.sh" --command "git reset --hard" \
  --cwd "$REPO" --chdir "$REPO" -- HOME="$TEST_TMPDIR/home" CLAUDE_CODE_SESSION_ATTENDED=1
assert_contains "block-dangerous-git: the reason ends with the command to run with the ! prefix" \
  "$GUARD_ERR" $'with the ! prefix:\n! git reset --hard'
guard_invoke --hook "$HOOK_DIR/block-root-delete-target.sh" --command "rm -rf /etc/x" \
  --cwd "$REPO" --chdir "$REPO" -- HOME="$TEST_TMPDIR/home" CLAUDE_CODE_SESSION_ATTENDED=1
assert_exit "block-root-delete-target: attended, a target outside the tree denies" 2 "$GUARD_RC"
assert_contains "block-root-delete-target: the reason ends with the command to run with the ! prefix" \
  "$GUARD_ERR" $'with the ! prefix:\n! rm -rf /etc/x'
guard_invoke --tool PowerShell --hook "$HOOK_DIR/block-dangerous-git.sh" --command "git reset --hard" \
  --cwd "$REPO" --chdir "$REPO" -- HOME="$TEST_TMPDIR/home"
assert_exit "block-dangerous-git: a PowerShell command denies" 2 "$GUARD_RC"
assert_contains "block-dangerous-git: a PowerShell command is handed over to run in PowerShell" \
  "$GUARD_ERR" $'themselves in PowerShell:\ngit reset --hard'

guard_invoke --hook "$HOOK_DIR/block-root-delete-target.sh" --command "rm -rf --no-preserve-root /" \
  --cwd "$REPO" --chdir "$REPO" -- HOME="$TEST_TMPDIR/home"
assert_exit "block-root-delete-target: a filesystem root delete denies" 2 "$GUARD_RC"
assert_contains "block-root-delete-target: a root delete says BLOCKED" "$GUARD_ERR" "BLOCKED"
assert_absent "block-root-delete-target: a root delete is never handed to the owner" "$GUARD_ERR" "! prefix"

UNSAFE_NOTE='holds characters that cannot be shown safely'
for unsafe in $'git reset --hard main\xe2\x80\xae' $'git reset --hard main\e[2K'; do
  label=$(printf '%q' "$unsafe")
  guard_invoke --hook "$HOOK_DIR/block-dangerous-git.sh" --command "$unsafe" \
    --cwd "$REPO" --chdir "$REPO" -- HOME="$TEST_TMPDIR/home"
  assert_exit "block-dangerous-git: $label denies" 2 "$GUARD_RC"
  assert_contains "block-dangerous-git: $label drops the owner tail" "$GUARD_ERR" "$UNSAFE_NOTE"
  assert_absent "block-dangerous-git: $label is not repeated" "$GUARD_ERR" "! prefix"
  guard_invoke --via dispatched --hook "$HOOK_DIR/block-dangerous-git.sh" --command "$unsafe" \
    --cwd "$REPO" --chdir "$REPO" -- HOME="$TEST_TMPDIR/home"
  assert_exit "run-guards: $label denies" 2 "$GUARD_RC"
  assert_contains "run-guards: $label drops the owner tail" "$GUARD_ERR" "$UNSAFE_NOTE"
  assert_absent "run-guards: $label is not repeated" "$GUARD_ERR" "! prefix"
  guard_invoke --hook "$HOOK_DIR/block-root-delete-target.sh" --command "rm -rf /etc/x${unsafe#git reset --hard main}" \
    --cwd "$REPO" --chdir "$REPO" -- HOME="$TEST_TMPDIR/home"
  assert_exit "block-root-delete-target: $label denies" 2 "$GUARD_RC"
  assert_contains "block-root-delete-target: $label drops the owner tail" "$GUARD_ERR" "$UNSAFE_NOTE"
  assert_absent "block-root-delete-target: $label is not repeated" "$GUARD_ERR" "! prefix"
done

DH_LIB="$TOP/plugins/disk-hygiene/lib"
for tail_tool in Bash PowerShell; do
  for tail_cmd in 'git reset --hard' $'git reset --hard main\xe2\x80\xae'; do
    label="$tail_tool $(printf '%q' "$tail_cmd")"
    guard_invoke --tool "$tail_tool" --hook "$HOOK_DIR/block-dangerous-git.sh" --command "$tail_cmd" \
      --cwd "$REPO" --chdir "$REPO" -- HOME="$TEST_TMPDIR/home"
    sh_tail="${GUARD_ERR#*$'\n'Do not retry}"
    node_tail=$(jq -n --arg t "$tail_tool" --arg c "$tail_cmd" --arg d "$REPO" \
      '{tool_name:$t,cwd:$d,tool_input:{command:$c}}' |
      HOME="$TEST_TMPDIR/home" node "$HOOK_DIR/block-dangerous-git.mjs" 2>&1 >/dev/null)
    node_tail="${node_tail#*$'\n'Do not retry}"
    py_tail=$(python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import guard_powershell_rules as g; print(g.owner_run_tail(sys.argv[2], sys.argv[3]))' \
      "$DH_LIB" "$tail_cmd" "$tail_tool")
    py_tail="${py_tail#Do not retry}"
    assert_contains "owner-run tail: refuse.sh prints a tail ($label)" "$sh_tail" " it another way. "
    assert_eq "owner-run tail: refuse.sh and block-dangerous-git.mjs agree ($label)" "$sh_tail" "$node_tail"
    assert_eq "owner-run tail: refuse.sh and disk-hygiene agree ($label)" "${sh_tail%$'\n'}" "$py_tail"
  done
done

RH_SCRIPTS="$TOP/plugins/repo-hygiene/skills/clean/scripts"
RH_DATA="$TEST_TMPDIR/repo-hygiene-data"
# shellcheck source=../../repo-hygiene/skills/clean/scripts/lib/run-marker.sh
source "$RH_SCRIPTS/lib/run-marker.sh"
RH_MARKER=""
run_marker_path_to RH_MARKER "$RH_DATA" never-asks
run_marker_write "$RH_MARKER"

withheld_by_all() {
  local ch="$1" out
  guard_invoke --hook "$HOOK_DIR/block-dangerous-git.sh" --command "git reset --hard a${ch}b" \
    --cwd "$REPO" --chdir "$REPO" -- HOME="$TEST_TMPDIR/home"
  [[ "$GUARD_ERR" == *"$UNSAFE_NOTE"* ]] && printf 'sh '
  out=$(jq -n --arg c "git reset --hard a${ch}b" --arg d "$REPO" '{tool_name:"Bash",cwd:$d,tool_input:{command:$c}}' |
    HOME="$TEST_TMPDIR/home" node "$HOOK_DIR/block-dangerous-git.mjs" 2>&1 >/dev/null)
  [[ "$out" == *"$UNSAFE_NOTE"* ]] && printf 'mjs '
  out=$(python3 -I -c 'import sys; sys.path.insert(0, sys.argv[1]); import guard_powershell_rules as g; print(g.owner_run_tail(sys.argv[2], "Bash"))' \
    "$DH_LIB" "git clean -fdx a${ch}b")
  [[ "$out" == *"$UNSAFE_NOTE"* ]] && printf 'py '
  out=$(jq -n --arg c "git clean -fdx a${ch}b" '{tool_name:"Bash",session_id:"never-asks",tool_input:{command:$c}}' |
    CLAUDE_PLUGIN_DATA="$RH_DATA" bash "$RH_SCRIPTS/destructive-guard.sh" 2>&1 >/dev/null)
  [[ "$out" == *"$UNSAFE_NOTE"* ]] && printf 'rh '
  return 0
}

ALL4='sh mjs py rh '
for ch in $'\x01' $'\x08' $'\x0a' $'\x1b' $'\x1f' $'\x7f' $'\xc2\x80' $'\xc2\x9f' $'\xc2\xad' $'\xd8\x9c' \
  $'\xe1\xa0\x8e' $'\xe2\x80\x8b' $'\xe2\x80\x8f' $'\xe2\x80\xa8' $'\xe2\x80\xa9' $'\xe2\x80\xaa' \
  $'\xe2\x80\xae' $'\xe2\x81\xa0' $'\xe2\x81\xa4' $'\xe2\x81\xa6' $'\xe2\x81\xa9' $'\xe2\x81\xaa' \
  $'\xe2\x81\xaf' $'\xef\xbb\xbf' $'\xf3\xa0\x81\x81' $'\xef\xb8\x8f' $'\xe1\xa0\x8b' $'\xe1\x85\x9f' \
  $'\xe1\x85\xa0' $'\xe3\x85\xa4' $'\xef\xbe\xa0' $'\xcd\x8f' $'\xe1\x9e\xb4' $'\xe1\xa0\x8f' $'\xe2\x81\xa5' \
  $'\xef\xbf\xb9' $'\xd8\x80' $'\xf0\x9d\x85\xb3' $'\xf0\x9b\xb2\xa0' $'\xf3\xa0\x84\x80' $'\xf3\xa0\xbf\xbf' \
  $'\xef\xb8\x80' $'\xee\x80\x80' $'\xc2\xa0' $'\xe3\x80\x80'; do
  assert_eq "unsafe set parity: $(printf '%q' "$ch") is withheld by every copy" "$ALL4" "$(withheld_by_all "$ch")"
done
for ch in $'\t' ' ' $'\xc3\xa9' $'\xe2\x80\x90' $'\xe2\x80\xb0' $'\xe2\x81\xb0' $'\xe2\x9c\x93' $'\xef\xb8\x90' \
  $'\xe3\x85\xa5' $'\xe1\x85\xa1'; do
  assert_eq "unsafe set parity: $(printf '%q' "$ch") is shown by every copy" "" "$(withheld_by_all "$ch")"
done
assert_eq "an unassigned character (U+0378) is withheld by the category-based copies only" 'mjs py ' \
  "$(withheld_by_all $'\xcd\xb8')"

echo "never-asks: $PASS passed, $FAIL failed"
((FAIL == 0))
