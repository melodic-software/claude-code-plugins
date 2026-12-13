#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/*  # copies the whole hooks directory

set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOP=$(git -C "$HOOK_DIR" rev-parse --show-toplevel)
TOP="${TOP//$'\r'/}"
mkdir -p "$TOP/.work"
TEST_TMPDIR="$(mktemp -d "$TOP/.work/never-asks-test.XXXXXX")"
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
  out=$(env "$@" node "$dir/settings-write-ask.mjs" <<<"$SETTINGS_PAYLOAD")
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
assert_contains "block-dangerous-git: a PowerShell command is handed over to run in PowerShell" \
  "$GUARD_ERR" $'themselves in PowerShell:\ngit reset --hard'

echo "never-asks: $PASS passed, $FAIL failed"
((FAIL == 0))
