#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/hooks.json

set -uo pipefail

unset CLAUDE_PROJECT_DIR CLAUDE_CONFIG_DIR XDG_CONFIG_HOME GIT_DIR GIT_WORK_TREE GIT_CONFIG \
  CLAUDE_CODE_SESSION_ATTENDED CLAUDE_CODE_ENTRYPOINT
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$SCRIPT_DIR/settings-write-ask.mjs"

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

WORK="$(mktemp -d)"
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
  env HOME="$FAKEHOME" "$@" node "$HOOK" <<<"$payload"
}

assert_denies "$(run Write "$REPO/.claude/settings.json")" \
  "project settings.json write denies"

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

assert_denies "$(run Write "$FAKEHOME/.claude/settings.local.json")" \
  "settings.local.json in the user settings directory denies"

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

out=$(printf 'not json at all' | node "$HOOK")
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
assert_denies "$(printf '{"tool_name":"Write","cwd":"C:\\\\repo","tool_input":{"file_path":"C:\\\\repo\\\\.claude\\\\settings.json"}}' | CLAUDE_CODE_SESSION_ATTENDED=1 node "$HOOK")" \
  "backslash paths normalize and deny"

assert_denies "$(printf '{"tool_name":"Write","cwd":"%s","tool_input":{"file_path":"%s/.claude/settings.json"}}' "$REPO" "$REPO" | HOME="$FAKEHOME" node "$HOOK")" \
  "CLAUDE_CODE_SESSION_ATTENDED unset denies"

assert_denies "$(run Write "$REPO/.claude/settings.json" "$REPO" "CLAUDE_CODE_SESSION_ATTENDED=0")" \
  "CLAUDE_CODE_SESSION_ATTENDED=0 (claude -p, --bg) denies"

assert_silent "$(run Write "$REPO/src/settings.json" "$REPO" "CLAUDE_CODE_SESSION_ATTENDED=0")" \
  "an unmatched path still passes silently"

git init -q --bare "$WORK/bare.git"
git init -q "$WORK/hp"
git -C "$WORK/hp" config core.hooksPath tools/git-hooks
git init -q --separate-git-dir "$WORK/sep.git" "$WORK/sep"
printf '[core]\n\thooksPath = ~/global-hooks\n' >"$FAKEHOME/.gitconfig"

for tool in Write Edit MultiEdit NotebookEdit; do
  assert_denies "$(run "$tool" "$FAKEHOME/.claude/hooks/chezmoi-apply-gate.py")" \
    "$tool into ~/.claude/hooks denies"
done
assert_denies "$(run Write "$FAKEHOME/.claude/hooks/nested/gate.sh")" \
  "a nested file under ~/.claude/hooks denies"
assert_denies "$(run Write "$FAKEHOME/.config/agent-hooks/gate.sh")" \
  "a file under ~/.config/agent-hooks denies"
assert_denies "$(run Write "$WORK/xdg/agent-hooks/gate.sh" "$REPO" "XDG_CONFIG_HOME=$WORK/xdg")" \
  "agent-hooks under a relocated XDG_CONFIG_HOME denies"
assert_denies "$(run Write "$FAKEHOME/.claude/plugins/cache/m/guardrails/7.1.3/hooks/hooks.json")" \
  "a file in the installed plugin cache denies"
assert_denies "$(run Write "$FAKEHOME/.claude/plugins/cache/m/guardrails/7.1.3/README.md")" \
  "any file in the installed plugin cache denies"
assert_denies "$(run Write "$FAKEHOME/.claude/plugins/data/p-m/hooks/state.sh")" \
  "a hooks file under the plugin data directory denies"
assert_denies "$(run Write "$WORK/cfg/hooks/gate.sh" "$REPO" "CLAUDE_CONFIG_DIR=$WORK/cfg")" \
  "hooks under CLAUDE_CONFIG_DIR denies"
assert_denies "$(run Write "$REPO/.git/hooks/pre-commit")" \
  "a repository's .git/hooks file denies"
assert_denies "$(run Write "$REPO/.git/hooks/pre-commit" "$WORK/wt")" \
  "the common-dir hooks file denies from a linked worktree"
assert_denies "$(run Write "$WORK/bare.git/hooks/post-receive")" \
  "a bare repository's hooks file denies"
assert_denies "$(run Write "$WORK/sep.git/hooks/pre-commit")" \
  "a separate git dir's hooks file denies"
assert_denies "$(run Write "$REPO/.githooks/pre-commit")" \
  "a .githooks file denies"
assert_denies "$(run Edit "$REPO/.husky/pre-commit")" \
  "a .husky file denies"
assert_denies "$(run Write "$WORK/hp/tools/git-hooks/pre-commit" "$WORK/hp")" \
  "a file in the repository's core.hooksPath denies"
assert_denies "$(run Write "$FAKEHOME/global-hooks/pre-push" "$REPO" "GIT_CONFIG_GLOBAL=$FAKEHOME/.gitconfig")" \
  "a file in the global core.hooksPath denies"
assert_denies "$(run Edit "$REPO/.git/config")" \
  "a repository's .git/config denies"
assert_denies "$(run Edit "$REPO/.git/config.worktree")" \
  "config.worktree denies"
assert_denies "$(run Edit "$REPO/.git/worktrees/wt/config.worktree")" \
  "a linked worktree's config.worktree denies"
assert_denies "$(run Edit "$WORK/bare.git/config")" \
  "a bare repository's config denies"
assert_denies "$(run Edit "$FAKEHOME/.gitconfig")" \
  "the home .gitconfig denies"
assert_denies "$(run Edit "$FAKEHOME/.config/git/config")" \
  "the home .config/git/config denies"

assert_denies "$(run Write "$FAKEHOME/.claude/x/../settings.json")" \
  "a dot-dot segment in a settings path denies"
assert_denies "$(run Write "$FAKEHOME//.claude/hooks/gate.sh")" \
  "a doubled slash in a hooks path denies"
assert_denies "$(run Write "$FAKEHOME/.claude/./hooks/gate.sh")" \
  "a dot segment in a hooks path denies"
assert_denies "$(run Edit "$REPO/.git/x/../config")" \
  "a dot-dot segment in a git config path denies"
# shellcheck disable=SC2088  # the literal ~/ is the payload under test
assert_denies "$(run Write "~/.claude/settings.json")" \
  "a home-relative ~/ path denies"
ln -s "$FAKEHOME/.claude" "$WORK/link"
assert_denies "$(run Write "$WORK/link/hooks/gate.sh")" \
  "a write through a symlink into ~/.claude/hooks denies"
assert_denies "$(run Write "$WORK/link/settings.json")" \
  "a write through a symlink onto settings denies"
assert_denies "$(run Write "$FAKEHOME/.claude/plugins/installed_plugins.json")" \
  "installed_plugins.json denies"
assert_denies "$(run Write "$FAKEHOME/.claude/plugins/known_marketplaces.json")" \
  "known_marketplaces.json denies"
assert_denies "$(run Write "$FAKEHOME/.claude/plugins/marketplaces/m/plugins/g/hooks/hooks.json")" \
  "a marketplace clone file denies"

deny_tools() {
  local label="$1" tool
  shift
  for tool in Write Edit MultiEdit; do
    assert_denies "$(run "$tool" "$@")" "$tool: $label"
  done
}

deny_tools "project settings.json" "$REPO/.claude/settings.json"
deny_tools "project settings.local.json" "$REPO/.claude/settings.local.json"
deny_tools "main checkout settings.local.json from a worktree" "$REPO/.claude/settings.local.json" "$WORK/wt"
deny_tools "managed-settings.json" "/etc/claude-code/managed-settings.json"
deny_tools "user settings.json" "$FAKEHOME/.claude/settings.json"
deny_tools "user settings.local.json" "$FAKEHOME/.claude/settings.local.json"
deny_tools "CLAUDE_CONFIG_DIR settings" "$WORK/cfg/settings.json" "$REPO" "CLAUDE_CONFIG_DIR=$WORK/cfg"
deny_tools "a hook" "$FAKEHOME/.claude/hooks/chezmoi-apply-gate.py"
deny_tools "agent-hooks" "$FAKEHOME/.config/agent-hooks/gate.sh"
deny_tools "plugin cache" "$FAKEHOME/.claude/plugins/cache/m/guardrails/7.1.3/hooks/hooks.json"
deny_tools "plugin data hooks" "$FAKEHOME/.claude/plugins/data/p-m/hooks/state.sh"
deny_tools "installed_plugins.json" "$FAKEHOME/.claude/plugins/installed_plugins.json"
deny_tools "known_marketplaces.json" "$FAKEHOME/.claude/plugins/known_marketplaces.json"
deny_tools "marketplace clone" "$FAKEHOME/.claude/plugins/marketplaces/m/plugins/g/hooks/hooks.json"
deny_tools ".git/hooks" "$REPO/.git/hooks/pre-commit"
deny_tools "bare repository hooks" "$WORK/bare.git/hooks/post-receive"
deny_tools "separate git dir hooks" "$WORK/sep.git/hooks/pre-commit"
deny_tools ".githooks" "$REPO/.githooks/pre-commit"
deny_tools ".husky" "$REPO/.husky/pre-commit"
deny_tools "repository core.hooksPath" "$WORK/hp/tools/git-hooks/pre-commit" "$WORK/hp"
deny_tools "global core.hooksPath" "$FAKEHOME/global-hooks/pre-push" "$REPO" "GIT_CONFIG_GLOBAL=$FAKEHOME/.gitconfig"
deny_tools ".git/config" "$REPO/.git/config"
deny_tools "config.worktree" "$REPO/.git/worktrees/wt/config.worktree"
deny_tools "bare repository config" "$WORK/bare.git/config"
deny_tools "home .gitconfig" "$FAKEHOME/.gitconfig"
deny_tools "home .config/git/config" "$FAKEHOME/.config/git/config"
deny_tools "a symlink into hooks" "$WORK/link/hooks/gate.sh"

mkdir -p "$FAKEHOME/.claude/hooks/sub"
ln -s "$FAKEHOME/.claude/hooks/sub" "$WORK/alias"
deny_tools "a dot-dot after a symlink resolves through the link first" "$WORK/alias/../gate.sh"

git init -q "$WORK/hp2"
git -C "$WORK/hp2" config core.hooksPath ../shared-hooks
deny_tools "a core.hooksPath outside the repository, from its cwd" "$WORK/shared-hooks/pre-commit" "$WORK/hp2"

mkdir -p "$FAKEHOME/.config/git"
printf '[core]\n\thooksPath = ~/xdg-hooks\n' >"$FAKEHOME/.config/git/config"
deny_tools "the hooksPath from ~/.gitconfig when the XDG file also sets one" "$FAKEHOME/global-hooks/pre-push" "$REPO" "GIT_CONFIG_GLOBAL="
deny_tools "the hooksPath from the XDG git config" "$FAKEHOME/xdg-hooks/pre-push" "$REPO" "GIT_CONFIG_GLOBAL="
deny_tools "a repository hooksPath beside a global one" "$WORK/hp/tools/git-hooks/pre-commit" "$WORK/hp" "GIT_CONFIG_GLOBAL="
git init -q "$WORK/hp3"
printf '[core]\n\thooksPath = tools/hooks # shared hooks\n' >>"$WORK/hp3/.git/config"
deny_tools "a core.hooksPath with an inline # comment" "$WORK/hp3/tools/hooks/pre-commit" "$WORK/hp3"
git init -q "$WORK/hp4"
printf '[core]\n\thooksPath = "tools/quoted hooks" ; note\n' >>"$WORK/hp4/.git/config"
deny_tools "a quoted core.hooksPath with a ; comment" "$WORK/hp4/tools/quoted hooks/pre-commit" "$WORK/hp4"
git init -q "$WORK/hp5"
printf '[Core]\n\tHooksPath=tools/\\"q\\"hooks\n' >>"$WORK/hp5/.git/config"
deny_tools "a core.hooksPath with an escaped quote" "$WORK/hp5/tools/\\\"q\\\"hooks/pre-commit" "$WORK/hp5"

assert_silent "$(run Write "$REPO/plugins/guardrails/hooks/new-guard.sh")" \
  "a project's own plugins/*/hooks folder passes silently"
assert_silent "$(run Write "$REPO/src/hooks/useThing.ts")" \
  "a project's src/hooks folder passes silently"
assert_silent "$(run Write "$WORK/hp/tools/other/x.sh" "$WORK/hp")" \
  "a file beside the core.hooksPath directory passes silently"
assert_silent "$(run Write "$FAKEHOME/.claude/plugins/data/p-m/state.json")" \
  "plugin data outside a hooks folder passes silently"
assert_silent "$(run Write "$FAKEHOME/.claude/notes.md")" \
  "another file in the user settings directory passes silently"
assert_silent "$(run Write "$REPO/docs/config")" \
  "a file named config outside a git directory passes silently"
assert_silent "$(run Read "$FAKEHOME/.claude/hooks/chezmoi-apply-gate.py")" \
  "reading a hook passes silently"

matcher=$(node -e '
  const h = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
  const row = h.hooks.PreToolUse.find((r) =>
    r.hooks.some((c) => JSON.stringify(c).includes("settings-write-ask")));
  process.stdout.write(row ? row.matcher : "");
' "$SCRIPT_DIR/hooks.json")
if [[ "$matcher" == "Write|Edit|MultiEdit|NotebookEdit" ]]; then
  ok "hooks.json routes exactly Write, Edit, MultiEdit and NotebookEdit to the hook"
else
  fail "hooks.json matcher is '$matcher'"
fi

echo
echo "passed: $PASS, failed: $FAIL"
[[ $FAIL -eq 0 ]] || exit 1
