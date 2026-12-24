#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/hooks.json

set -uo pipefail

unset CLAUDE_PROJECT_DIR CLAUDE_CONFIG_DIR CLAUDE_CODE_SESSION_ATTENDED

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/settings-write-ask.sh"
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"

assert_denies() { assert_contains "$1" "$2" '"permissionDecision":"deny"'; }

WORK="$(mktemp -d)" || exit 2
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT
FAKEHOME="$WORK/home"
REPO="$WORK/repo"
mkdir -p "$FAKEHOME/.claude" "$REPO/sub"
git init -q "$REPO"
git -C "$REPO" -c user.name=t -c user.email=t@t -c commit.gpgsign=false -c core.hooksPath=/dev/null \
  commit -q --allow-empty -m init
git -C "$REPO" worktree add -q --detach "$WORK/wt"

run() {
  local tool="$1" path="$2" cwd="${3:-$REPO}"
  shift $(($# < 3 ? $# : 3))
  local payload
  payload=$(printf '{"tool_name":"%s","cwd":"%s","tool_input":{"file_path":"%s"}}' "$tool" "$cwd" "$path")
  env HOME="$FAKEHOME" "$@" bash "$HOOK" <<<"$payload"
}

assert_denies "project settings.json write denies with CLAUDE_CODE_SESSION_ATTENDED unset" \
  "$(run Write "$REPO/.claude/settings.json")"

assert_denies "settings.local.json edit denies" \
  "$(run Edit "$REPO/.claude/settings.local.json")"

assert_denies "settings at the git toplevel denies from a subdirectory cwd" \
  "$(run Edit "$REPO/.claude/settings.local.json" "$REPO/sub")"

assert_denies "the main checkout's settings.local.json denies from a linked worktree cwd" \
  "$(run Edit "$REPO/.claude/settings.local.json" "$WORK/wt")"

assert_denies "managed-settings.json under a relocated PROGRAMFILES denies" \
  "$(run Write "$WORK/pf/ClaudeCode/managed-settings.json" "$REPO" "PROGRAMFILES=$WORK/pf")"

assert_denies "settings under CLAUDE_PROJECT_DIR denies" \
  "$(run Write "$WORK/elsewhere/.claude/settings.json" "$REPO" "CLAUDE_PROJECT_DIR=$WORK/elsewhere")"

assert_denies "managed-settings.json in the managed directory denies" \
  "$(run Write "/etc/claude-code/managed-settings.json")"

assert_denies "a managed-settings.d drop-in denies" \
  "$(run Write "/etc/claude-code/managed-settings.d/10-team.json")"

assert_contains "the deny reason hands the change to the owner" \
  "$(run Write "$FAKEHOME/.claude/settings.json")" 'show the owner the file and the exact change'

assert_denies "settings in CLAUDE_CONFIG_DIR denies" \
  "$(run Write "$WORK/cfg/settings.json" "$REPO" "CLAUDE_CONFIG_DIR=$WORK/cfg")"

assert_silent "a fixture .claude/settings.json below the project root passes silently" \
  "$(run Write "$REPO/tests/fixtures/.claude/settings.json")"

assert_silent "a nested .claude/settings.local.json outside cwd and root passes silently" \
  "$(run Write "$REPO/sub/.claude/settings.local.json")"

assert_silent "a repository-root settings.json passes silently from a subdirectory cwd" \
  "$(run Write "$REPO/.claude/settings.json" "$REPO/sub")"

assert_silent "settings.local.json in the user settings directory passes silently" \
  "$(run Write "$FAKEHOME/.claude/settings.local.json")"

assert_silent "a managed-settings.json outside the managed directory passes silently" \
  "$(run Write "$REPO/docs/managed-settings.json")"

assert_silent "a non-.claude settings.json passes silently" \
  "$(run Write "$REPO/src/settings.json")"

assert_silent "other .claude files pass silently" \
  "$(run Write "$REPO/.claude/skills/x/SKILL.md")"

assert_silent "non-mutating tools pass silently" \
  "$(run Read "$REPO/.claude/settings.json")"

assert_silent "kill switch disables the checkpoint" \
  "$(run Write "$REPO/.claude/settings.json" "$REPO" "CLAUDE_PLUGIN_OPTION_SETTINGS_WRITE_ASK_ENABLED=false")"

out=$(printf 'not json at all' | bash "$HOOK")
assert_exit "garbage input fails open" 0 "$?"
assert_silent "garbage input prints nothing" "$out"

assert_denies "case-variant settings path still denies (case-insensitive filesystems)" \
  "$(run Write "$REPO/.claude/Settings.json")"

assert_denies "case-variant settings.local path still denies" \
  "$(run Edit "$REPO/.claude/settings.LOCAL.json")"

# portability-ok: the doubled backslashes are literal JSON escapes for printf, not a GNU regex class
assert_denies "backslash paths normalize and deny" \
  "$(printf '{"tool_name":"Write","cwd":"C:\\\\repo","tool_input":{"file_path":"C:\\\\repo\\\\.claude\\\\settings.json"}}' | CLAUDE_CODE_SESSION_ATTENDED=1 bash "$HOOK")"

WIN_HOME_DIR="Users/example"
assert_denies "MSYS HOME matches Windows drive-letter user settings.json" \
  "$(printf '{"tool_name":"Write","cwd":"C:/repo","tool_input":{"file_path":"C:/%s/.claude/settings.json"}}' "$WIN_HOME_DIR" | OSTYPE=msys HOME="/c/$WIN_HOME_DIR" bash "$HOOK")"

WIN_HOME_BS='Users\\example'
# portability-ok: doubled backslashes are literal JSON escapes for printf
assert_denies "MSYS HOME matches Windows backslash user settings.json" \
  "$(printf '{"tool_name":"Write","cwd":"C:\\\\repo","tool_input":{"file_path":"C:\\\\%s\\\\.claude\\\\settings.json"}}' "$WIN_HOME_BS" | OSTYPE=msys HOME="/c/$WIN_HOME_DIR" bash "$HOOK")"

NO_JQ_BIN="$WORK/no-jq-bin"
mkdir -p "$NO_JQ_BIN"
for _cmd in bash env git grep printf tr; do
  _p=$(command -v "$_cmd" 2>/dev/null || true)
  [[ -n "$_p" ]] && ln -sf "$_p" "$NO_JQ_BIN/$_cmd"
done
assert_silent "missing jq: jq_crlf_free defines no jq function" \
  "$(
    unset -f jq
    PATH="$NO_JQ_BIN" OSTYPE=msys jq_crlf_free
    declare -F jq
  )"
assert_denies "missing jq: small settings.json payload still denies via fast path" \
  "$(printf '{"tool_name":"Write","cwd":"%s","tool_input":{"file_path":"%s/.claude/settings.json"}}' "$REPO" "$REPO" | env PATH="$NO_JQ_BIN" HOME="$FAKEHOME" bash "$HOOK")"
LARGE_PAD=$(printf '%05000d' 0)
assert_denies "missing jq: large >4KB settings.json payload fails closed" \
  "$(printf '{"tool_name":"Write","cwd":"%s","tool_input":{"file_path":"%s/.claude/settings.json","content":"%s"}}' "$REPO" "$REPO" "$LARGE_PAD" | env PATH="$NO_JQ_BIN" HOME="$FAKEHOME" bash "$HOOK")"
assert_silent "missing jq: large non-settings payload passes silently" \
  "$(printf '{"tool_name":"Write","cwd":"%s","tool_input":{"file_path":"%s/src/app.js","content":"%s"}}' "$REPO" "$REPO" "$LARGE_PAD" | env PATH="$NO_JQ_BIN" HOME="$FAKEHOME" bash "$HOOK")"
assert_silent "missing jq: large non-settings payload mentioning settings.json in content passes silently" \
  "$(printf '{"tool_name":"Write","cwd":"%s","tool_input":{"file_path":"%s/docs/setup.md","content":"Edit .claude/settings.json %s"}}' "$REPO" "$REPO" "$LARGE_PAD" | env PATH="$NO_JQ_BIN" HOME="$FAKEHOME" bash "$HOOK")"

assert_denies "CLAUDE_CODE_SESSION_ATTENDED unset denies" \
  "$(printf '{"tool_name":"Write","cwd":"%s","tool_input":{"file_path":"%s/.claude/settings.json"}}' "$REPO" "$REPO" | HOME="$FAKEHOME" bash "$HOOK")"

assert_denies "CLAUDE_CODE_SESSION_ATTENDED=0 (claude -p, --bg) denies" \
  "$(run Write "$REPO/.claude/settings.json" "$REPO" "CLAUDE_CODE_SESSION_ATTENDED=0")"

assert_silent "an unmatched path still passes silently" \
  "$(run Write "$REPO/src/settings.json" "$REPO" "CLAUDE_CODE_SESSION_ATTENDED=0")"

matcher=$(node -e '
  const h = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
  const row = h.hooks.PreToolUse.find((r) =>
    r.hooks.some((c) => JSON.stringify(c).includes("settings-write-ask")));
  process.stdout.write(row ? row.matcher : "");
' "$HOOK_DIR/hooks.json")
assert_eq "hooks.json routes exactly Write, Edit and NotebookEdit to the hook" \
  "Write|Edit|NotebookEdit" "$matcher"

report
