#!/usr/bin/env bash

# shellcheck disable=SC2016,SC2088  # command strings are literal test input, never expanded here
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/.claude-plugin/plugin.json
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD_UNDER_TEST="$HOOK_DIR/warn-plugin-cache-walk.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_WARN_PLUGIN_CACHE_WALK_ENABLED

WARNING='walks the whole plugin cache'
VERSION_DIR='~/.claude/plugins/cache/melodic-software/guardrails/6.1.0'

warn() {
  local label="$1" command="$2" via
  shift 2
  for via in direct dispatched; do
    guard_invoke --via "$via" --command "$command" "$@"
    assert_exit "$label ($via)" 0 "$GUARD_RC" "$GUARD_ERR"
    assert_contains "$label ($via): warns in additionalContext" \
      "$(jq -r '.hookSpecificOutput.additionalContext // empty' <<<"$GUARD_OUT")" "$WARNING"
    assert_eq "$label ($via): sets no permission decision" "" \
      "$(jq -r '.hookSpecificOutput.permissionDecision // empty' <<<"$GUARD_OUT")"
  done
}

quiet() {
  local label="$1" command="$2" via
  shift 2
  for via in direct dispatched; do
    guard_invoke --via "$via" --command "$command" "$@"
    assert_exit "$label ($via)" 0 "$GUARD_RC" "$GUARD_ERR"
    assert_silent "$label ($via): no output" "$GUARD_OUT"
  done
}

warn "grep -rl over the cache" 'grep -rl foo ~/.claude/plugins/cache'
warn "du -sh of the cache" 'du -sh ~/.claude/plugins/cache'
warn "grep -rln over the plugins directory" 'grep -rln -i reviewer ~/.claude/plugins'
warn "grep.exe with an escaped alternation" 'grep.exe -rIl -i stop-process\|taskkill ~/.claude/plugins/cache'
warn "quoted pattern and a second root" 'grep -rl "only resolves at runtime" ~/.claude/hooks ~/.claude/plugins/cache'
warn "a quoted pattern holding a pipe" 'grep -rlE "az rest|az login" ~/.claude/plugins/cache'
warn "a marketplace directory with a trailing slash" 'grep -rln -i "git diff --no-index" "$HOME/.claude/plugins/cache/melodic-software/"'
warn "rg over one plugin's every version" 'rg -l foo ~/.claude/plugins/cache/melodic-software/guardrails'
warn "rg --files over the cache" 'rg --files ~/.claude/plugins/cache'
warn "rg --files with a glob over the cache" "rg --files -g '*.md' ~/.claude/plugins/cache"
warn "find with no depth bound" 'find ~/.claude/plugins/cache -name SKILL.md'
warn "a glob in place of the version" 'grep -R foo ~/.claude/plugins/cache/*/*/*/skills'
warn "behind timeout" 'timeout 60 grep -r foo ~/.claude/plugins/cache'
warn "behind timeout with a signal option" 'timeout -s KILL 60 grep -r foo ~/.claude/plugins/cache'
warn "grep -e then the cache" 'grep -r -e foo ~/.claude/plugins/cache'
warn "the config directory variable" 'grep -r foo "${CLAUDE_CONFIG_DIR}/plugins/cache"'
warn "a later segment of a pipeline" 'echo start; du -sh ~/.claude/plugins/cache | tail -1'
warn "PowerShell backslash path" 'grep.exe -r foo $env:USERPROFILE\.claude\plugins\cache' --tool PowerShell

quiet "one installed version" "grep -rl foo $VERSION_DIR"
quiet "a directory inside one version" "rg foo $VERSION_DIR/hooks"
quiet "find bounded to depth 4" 'find ~/.claude/plugins/cache -maxdepth 4 -name retirements.yaml'
quiet "grep without recursion" 'grep -l foo ~/.claude/plugins/cache/melodic-software'
quiet "grep of the registry file" 'grep foo ~/.claude/plugins/installed_plugins.json'
quiet "listing the cache" 'ls ~/.claude/plugins/cache'
quiet "a recursive grep of the repository" 'grep -r foo plugins/guardrails'
quiet "the walk inside echoed text" 'echo "grep -r foo ~/.claude/plugins/cache"'
quiet "the walk inside a commit message" 'git commit -m "warn on du -sh ~/.claude/plugins/cache"'
quiet "rg for the cache path as a pattern" "rg -n '.claude/plugins/cache' docs/"
quiet "grep for the plugins path as a pattern" 'grep -rn "~/.claude/plugins" plugins/'
quiet "grep -e with the cache path as the pattern" 'grep -r -e ~/.claude/plugins/cache docs'
quiet "find with the cache path in an expression" "find . -path '*/.claude/plugins/*'"

TRANSCRIPT='/home/<user>/.claude/projects/-home-user-repo/0b7c5e1a.jsonl'
realistic_payload() {
  jq -n --arg c "$1" --arg t "$TRANSCRIPT" --arg d "${2:-/home/<user>/repo}" \
    '{session_id:"0b7c5e1a",transcript_path:$t,cwd:$d,permission_mode:"default",
      hook_event_name:"PreToolUse",tool_name:"Bash",
      tool_input:{command:$c,description:"run it"},tool_use_id:"toolu_01"}'
}
real() {
  local label="$1" verdict="$2" command="$3" via
  for via in direct dispatched; do
    guard_invoke --via "$via" --payload "$(realistic_payload "$command" "${4-}")"
    assert_exit "$label with a transcript path ($via)" 0 "$GUARD_RC" "$GUARD_ERR"
    if [[ "$verdict" == warn ]]; then
      assert_contains "$label with a transcript path ($via): warns" "$GUARD_OUT" "$WARNING"
    else
      assert_silent "$label with a transcript path ($via): no output" "$GUARD_OUT"
    fi
  done
}
real "grep -rl over the cache" warn 'grep -rl foo ~/.claude/plugins/cache'
real "the config directory variable" warn 'grep -r foo "${CLAUDE_CONFIG_DIR}/plugins/cache"'
real "a recursive grep of the repository" quiet 'grep -r foo plugins/guardrails'
real "one installed version" quiet "grep -rl foo $VERSION_DIR"
real "a cwd under the config directory" quiet 'grep -r foo .' '/home/<user>/.claude/plugins/cache'

HIDE_JQ="$TEST_TMPDIR/hide-jq.sh"
printf '%s\n' \
  'command() { local a; for a in "$@"; do [[ "$a" == jq ]] && return 1; done; builtin command "$@"; }' \
  'jq() { return 127; }' >"$HIDE_JQ"
fast_exit() {
  local label="$1" expect="$2" payload="$3" out
  out=$(env BASH_ENV="$HIDE_JQ" bash "$GUARD_UNDER_TEST" <<<"$payload" 2>&1)
  if [[ "$expect" == before-jq ]]; then
    assert_silent "$label: exits before jq" "$out"
  else
    assert_contains "$label: reaches the jq check" "$out" "jq"
  fi
}
fast_exit "an unrelated command beside a transcript path" before-jq \
  "$(realistic_payload 'git status')"
fast_exit "a cwd under the config directory" before-jq \
  "$(realistic_payload 'ls' '/home/<user>/.claude')"
fast_exit "a command with an escaped quote before .claude/" reaches-jq \
  "$(realistic_payload 'echo "x" ~/.claude/plugins')"
fast_exit "a PowerShell backslash path" reaches-jq \
  "$(realistic_payload 'dir $env:USERPROFILE\.claude\plugins')"
fast_exit "the config directory variable" reaches-jq \
  "$(realistic_payload 'ls "$CLAUDE_CONFIG_DIR"')"
BS=$'\x5c'
fast_exit "a Windows transcript path" before-jq \
  "$(TRANSCRIPT="C:${BS}Users${BS}<user>${BS}.claude${BS}projects${BS}x.jsonl" realistic_payload 'git status')"
KEY=""
for hex in 63 6f 6d 6d 61 6e 64; do KEY+="${BS}u00$hex"; done
fast_exit "a unicode-escaped key falls back to the whole payload" reaches-jq \
  "{\"transcript_path\":\"$TRANSCRIPT\",\"tool_input\":{\"$KEY\":\"git status\"}}"

expect_both "kill switch off: silent" 0 --command 'grep -rl foo ~/.claude/plugins/cache' \
  -- CLAUDE_PLUGIN_OPTION_WARN_PLUGIN_CACHE_WALK_ENABLED=false
guard_invoke --command 'grep -rl foo ~/.claude/plugins/cache' -- CLAUDE_PLUGIN_OPTION_WARN_PLUGIN_CACHE_WALK_ENABLED=false
assert_silent "kill switch off: no output" "$GUARD_OUT"

for event in PreToolUse PreSkillShellCommand; do
  if [[ "$event" == PreToolUse ]]; then
    row=$(jq -r '.hooks.PreToolUse[] | select(.matcher == "Bash|PowerShell") | .hooks[] | ([.command // ""] + (.args // [])) | map(tostring) | join(" ")' "$HOOK_DIR/hooks.json")
  else
    row=$(jq -r '.hooks.PreSkillShellCommand[] | .hooks[] | ([.command // ""] + (.args // [])) | map(tostring) | join(" ")' "$HOOK_DIR/hooks.json")
  fi
  assert_contains "hooks.json runs the guard on the $event Bash|PowerShell row" "$row" " warn-plugin-cache-walk.sh"
done
assert_eq "hooks.json adds no row for the guard" 2 \
  "$(jq '[.hooks[][] | .hooks[] | select((([.command // ""] + (.args // [])) | map(tostring) | join(" ")) | contains(" warn-plugin-cache-walk.sh"))] | length' "$HOOK_DIR/hooks.json")"
assert_eq "plugin.json declares the kill switch, default on" "true" \
  "$(jq -r '.userConfig.warn_plugin_cache_walk_enabled.default' "$HOOK_DIR/../.claude-plugin/plugin.json")"

report
