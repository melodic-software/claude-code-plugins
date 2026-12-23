#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/hooks.json

set -uo pipefail

unset CLAUDE_PROJECT_DIR CLAUDE_CONFIG_DIR GIT_DIR GIT_WORK_TREE GIT_CONFIG \
  CLAUDE_CODE_SESSION_ATTENDED CLAUDE_CODE_ENTRYPOINT
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$SCRIPT_DIR/settings-write-ask.sh"

PASS=0
FAIL=0
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}
assert_denies() {
  if grep -q '"permissionDecision":"deny"' <<<"$1"; then
    ok "$2"
  else
    fail "$2 — no deny in output: $1"
  fi
}
assert_silent() {
  if [[ -z "$1" ]]; then
    ok "$2"
  else
    fail "$2 — unexpected output: $1"
  fi
}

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

assert_denies "$(run Write "$REPO/.claude/settings.json")" \
  "project settings.json write denies with CLAUDE_CODE_SESSION_ATTENDED unset"

assert_denies "$(run Edit "$REPO/.claude/settings.local.json")" \
  "settings.local.json edit denies"

assert_denies "$(run Edit "$REPO/.claude/settings.local.json" "$REPO/sub")" \
  "settings at the git toplevel denies from a subdirectory cwd"

assert_denies "$(run Edit "$REPO/.claude/settings.local.json" "$WORK/wt")" \
  "the main checkout's settings.local.json denies from a linked worktree cwd"

assert_denies "$(run Write "$WORK/pf/ClaudeCode/managed-settings.json" "$REPO" "PROGRAMFILES=$WORK/pf")" \
  "managed-settings.json under a relocated PROGRAMFILES denies"

assert_denies "$(run Write "$WORK/elsewhere/.claude/settings.json" "$REPO" "CLAUDE_PROJECT_DIR=$WORK/elsewhere")" \
  "settings under CLAUDE_PROJECT_DIR denies"

assert_denies "$(run Write "/etc/claude-code/managed-settings.json")" \
  "managed-settings.json in the managed directory denies"

assert_denies "$(run Write "/etc/claude-code/managed-settings.d/10-team.json")" \
  "a managed-settings.d drop-in denies"

out=$(run Write "$FAKEHOME/.claude/settings.json")
if grep -q 'show the owner the file and the exact change' <<<"$out"; then
  ok "the deny reason hands the change to the owner"
else
  fail "owner hand-off missing: $out"
fi

assert_denies "$(run Write "$WORK/cfg/settings.json" "$REPO" "CLAUDE_CONFIG_DIR=$WORK/cfg")" \
  "settings in CLAUDE_CONFIG_DIR denies"

assert_silent "$(run Write "$REPO/tests/fixtures/.claude/settings.json")" \
  "a fixture .claude/settings.json below the project root passes silently"

assert_silent "$(run Write "$REPO/sub/.claude/settings.local.json")" \
  "a nested .claude/settings.local.json outside cwd and root passes silently"

assert_silent "$(run Write "$REPO/.claude/settings.json" "$REPO/sub")" \
  "a repository-root settings.json passes silently from a subdirectory cwd"

assert_silent "$(run Write "$FAKEHOME/.claude/settings.local.json")" \
  "settings.local.json in the user settings directory passes silently"

assert_silent "$(run Write "$REPO/docs/managed-settings.json")" \
  "a managed-settings.json outside the managed directory passes silently"

assert_silent "$(run Write "$REPO/src/settings.json")" \
  "a non-.claude settings.json passes silently"

assert_silent "$(run Write "$REPO/.claude/skills/x/SKILL.md")" \
  "other .claude files pass silently"

assert_silent "$(run Read "$REPO/.claude/settings.json")" \
  "non-mutating tools pass silently"

assert_silent "$(run Write "$REPO/.claude/settings.json" "$REPO" "CLAUDE_PLUGIN_OPTION_SETTINGS_WRITE_ASK_ENABLED=false")" \
  "kill switch disables the checkpoint"

out=$(printf 'not json at all' | bash "$HOOK")
rc=$?
if [[ $rc -eq 0 && -z "$out" ]]; then
  ok "garbage input fails open (exit 0, no output)"
else
  fail "garbage input: rc=$rc out=$out"
fi

assert_denies "$(run Write "$REPO/.claude/Settings.json")" \
  "case-variant settings path still denies (case-insensitive filesystems)"

assert_denies "$(run Edit "$REPO/.claude/settings.LOCAL.json")" \
  "case-variant settings.local path still denies"

# Windows-style path separators must still match.
# portability-ok: the doubled backslashes are literal JSON escapes for printf, not a GNU regex class
assert_denies "$(printf '{"tool_name":"Write","cwd":"C:\\\\repo","tool_input":{"file_path":"C:\\\\repo\\\\.claude\\\\settings.json"}}' | CLAUDE_CODE_SESSION_ATTENDED=1 bash "$HOOK")" \
  "backslash paths normalize and deny"

WIN_HOME_DIR="Users/example"
assert_denies "$(printf '{"tool_name":"Write","cwd":"C:/repo","tool_input":{"file_path":"C:/%s/.claude/settings.json"}}' "$WIN_HOME_DIR" | OSTYPE=msys HOME="/c/$WIN_HOME_DIR" bash "$HOOK")" \
  "MSYS HOME matches Windows drive-letter user settings.json"

WIN_HOME_BS='Users\\example'
# portability-ok: doubled backslashes are literal JSON escapes for printf
assert_denies "$(printf '{"tool_name":"Write","cwd":"C:\\\\repo","tool_input":{"file_path":"C:\\\\%s\\\\.claude\\\\settings.json"}}' "$WIN_HOME_BS" | OSTYPE=msys HOME="/c/$WIN_HOME_DIR" bash "$HOOK")" \
  "MSYS HOME matches Windows backslash user settings.json"

NO_JQ_BIN="$WORK/no-jq-bin"
mkdir -p "$NO_JQ_BIN"
for _cmd in bash env git grep printf tr; do
  _p=$(command -v "$_cmd" 2>/dev/null || true)
  [[ -n "$_p" ]] && ln -sf "$_p" "$NO_JQ_BIN/$_cmd"
done
assert_denies "$(printf '{"tool_name":"Write","cwd":"%s","tool_input":{"file_path":"%s/.claude/settings.json"}}' "$REPO" "$REPO" | env PATH="$NO_JQ_BIN" HOME="$FAKEHOME" bash "$HOOK")" \
  "missing jq: small settings.json payload still denies via fast path"
LARGE_PAD=$(printf '%05000d' 0)
assert_denies "$(printf '{"tool_name":"Write","cwd":"%s","tool_input":{"file_path":"%s/.claude/settings.json","content":"%s"}}' "$REPO" "$REPO" "$LARGE_PAD" | env PATH="$NO_JQ_BIN" HOME="$FAKEHOME" bash "$HOOK")" \
  "missing jq: large >4KB settings.json payload fails closed"
assert_silent "$(printf '{"tool_name":"Write","cwd":"%s","tool_input":{"file_path":"%s/src/app.js","content":"%s"}}' "$REPO" "$REPO" "$LARGE_PAD" | env PATH="$NO_JQ_BIN" HOME="$FAKEHOME" bash "$HOOK")" \
  "missing jq: large non-settings payload passes silently"
assert_silent "$(printf '{"tool_name":"Write","cwd":"%s","tool_input":{"file_path":"%s/docs/setup.md","content":"Edit .claude/settings.json %s"}}' "$REPO" "$REPO" "$LARGE_PAD" | env PATH="$NO_JQ_BIN" HOME="$FAKEHOME" bash "$HOOK")" \
  "missing jq: large non-settings payload mentioning settings.json in content passes silently"

assert_denies "$(printf '{"tool_name":"Write","cwd":"%s","tool_input":{"file_path":"%s/.claude/settings.json"}}' "$REPO" "$REPO" | HOME="$FAKEHOME" bash "$HOOK")" \
  "CLAUDE_CODE_SESSION_ATTENDED unset denies"

assert_denies "$(run Write "$REPO/.claude/settings.json" "$REPO" "CLAUDE_CODE_SESSION_ATTENDED=0")" \
  "CLAUDE_CODE_SESSION_ATTENDED=0 (claude -p, --bg) denies"

assert_silent "$(run Write "$REPO/src/settings.json" "$REPO" "CLAUDE_CODE_SESSION_ATTENDED=0")" \
  "an unmatched path still passes silently"

matcher=$(node -e '
  const h = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
  const row = h.hooks.PreToolUse.find((r) =>
    r.hooks.some((c) => JSON.stringify(c).includes("settings-write-ask")));
  process.stdout.write(row ? row.matcher : "");
' "$SCRIPT_DIR/hooks.json")
if [[ "$matcher" == "Write|Edit|NotebookEdit" ]]; then
  ok "hooks.json routes exactly Write, Edit and NotebookEdit to the hook"
else
  fail "hooks.json matcher is '$matcher'"
fi

echo
echo "passed: $PASS, failed: $FAIL"
[[ $FAIL -eq 0 ]] || exit 1
