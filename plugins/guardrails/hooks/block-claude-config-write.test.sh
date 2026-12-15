#!/usr/bin/env bash

# shellcheck disable=SC2016  # command strings are literal test input, never expanded here
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/.claude-plugin/plugin.json
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD_UNDER_TEST="$HOOK_DIR/block-claude-config-write.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_SETTINGS_WRITE_ASK_ENABLED CLAUDE_CONFIG_DIR CLAUDE_PROJECT_DIR XDG_CONFIG_HOME

FAKEHOME="$TEST_TMPDIR/home"
REPO="$TEST_TMPDIR/repo"
mkdir -p "$FAKEHOME/.claude/hooks" "$REPO/.claude"
ENVS=(HOME="$FAKEHOME" USERPROFILE="$FAKEHOME")

REASON='show the owner the file and the exact change'

deny() {
  local label="$1" command="$2" tool="${3:-Bash}" via
  for via in direct dispatched; do
    guard_invoke --via "$via" --tool "$tool" --command "$command" --cwd "$REPO" -- "${ENVS[@]}"
    assert_eq "$label ($via): denied" deny \
      "$(jq -r '.hookSpecificOutput.permissionDecision // empty' <<<"$GUARD_OUT" 2>/dev/null)"
    assert_contains "$label ($via): reason" "$GUARD_OUT" "$REASON"
  done
}

allow() {
  local label="$1" command="$2" tool="${3:-Bash}" via
  for via in direct dispatched; do
    guard_invoke --via "$via" --tool "$tool" --command "$command" --cwd "$REPO" -- "${ENVS[@]}"
    assert_exit "$label ($via)" 0 "$GUARD_RC" "$GUARD_ERR"
    assert_absent "$label ($via): no deny" "$GUARD_OUT" permissionDecision
  done
}

deny "cp onto ~/.claude/settings.json" 'cp /tmp/x ~/.claude/settings.json'
deny "cp onto a deployed guard hook" 'cp /tmp/x ~/.claude/hooks/chezmoi-apply-gate.py'
deny "tee onto a deployed guard hook" 'echo x | tee ~/.claude/hooks/chezmoi-apply-gate.sh'
deny "redirect onto settings.local.json" 'echo {} > ~/.claude/settings.local.json'
deny "append redirect onto a hook" 'echo x >> ~/.claude/hooks/gate.sh'
deny "\$HOME form" 'cp /tmp/x "$HOME/.claude/settings.json"'
deny "\${HOME} form" 'cp /tmp/x ${HOME}/.claude/hooks/gate.sh'
deny "absolute home path" "cp /tmp/x $FAKEHOME/.claude/settings.json"
deny "mv onto a hook" 'mv /tmp/x ~/.claude/hooks/gate.sh'
deny "mv a hook away" 'mv ~/.claude/hooks/gate.sh /tmp/'
deny "install onto a hook" 'install -m 755 /tmp/x ~/.claude/hooks/gate.sh'
deny "ln over a hook" 'ln -sf /tmp/x ~/.claude/hooks/gate.sh'
deny "rsync into the hooks dir" 'rsync -a /tmp/stage/ ~/.claude/hooks/'
deny "dd of= onto settings" 'dd if=/tmp/x of=$HOME/.claude/settings.json'
deny "sed -i on settings" "sed -i 's/a/b/' ~/.claude/settings.json"
deny "chmod on a hook" 'chmod +x ~/.claude/hooks/gate.sh'
deny "rm a hook" 'rm ~/.claude/hooks/gate.sh'
deny "rm -rf the hooks dir" 'rm -rf ~/.claude/hooks'
deny "rm -rf an ancestor of the hooks dir" 'rm -rf ~/.claude'
deny "cp into the hooks dir by name" 'cp /tmp/settings.json ~/.claude/'
deny "cp -r contents into ~/.claude" 'cp -r /tmp/stage/. ~/.claude'
deny "sudo prefix" 'sudo cp /tmp/x ~/.claude/settings.json'
deny "agent-hooks" 'cp /tmp/x ~/.config/agent-hooks/gate.sh'
deny "plugin cache" 'cp /tmp/x ~/.claude/plugins/cache/m/guardrails/7.1.3/hooks/hooks.json'
deny "plugin data hooks" 'cp /tmp/x ~/.claude/plugins/data/p-m/hooks/x.sh'
deny "relative after cd" 'cd ~/.claude && cp /tmp/x settings.json'
deny "relative tee after cd" 'cd ~/.claude/hooks; tee gate.sh < /tmp/x'
deny "project settings, relative" 'cp /tmp/x .claude/settings.json'
deny "project settings.local, absolute" "echo {} > $REPO/.claude/settings.local.json"
deny "a variable assigned earlier" 'D=~/.claude/hooks; cp /tmp/x "$D/gate.sh"'
deny "bash -c operand" "bash -c 'cp /tmp/x ~/.claude/settings.json'"
deny "inside a command substitution" 'echo "$(cp /tmp/x ~/.claude/settings.json)"'
deny "an interpreter naming a hook" "python3 -c 'open(\"$FAKEHOME/.claude/hooks/gate.py\", \"w\")'"
deny "curl -o onto a hook" 'curl -sSo ~/.claude/hooks/gate.sh https://example.com/x'
deny "find -delete under the hooks dir" 'find ~/.claude/hooks -name "*.sh" -delete'

deny "PowerShell Set-Content" 'Set-Content -Path ~/.claude/settings.json -Value x' PowerShell
deny "PowerShell Add-Content" 'Add-Content $HOME/.claude/hooks/gate.ps1 "x"' PowerShell
deny "PowerShell Out-File" '"x" | Out-File $env:USERPROFILE/.claude/settings.json' PowerShell
deny "PowerShell Copy-Item" 'Copy-Item /tmp/x $env:USERPROFILE\.claude\hooks\gate.ps1' PowerShell
deny "PowerShell Copy-Item -Destination" 'Copy-Item -Path /tmp/x -Destination ~/.claude/settings.json' PowerShell
deny "PowerShell Move-Item" 'Move-Item /tmp/x ~/.claude/hooks/gate.ps1 -Force' PowerShell
deny "PowerShell New-Item" 'New-Item -ItemType File -Path ~/.claude/hooks/gate.ps1' PowerShell
deny "PowerShell Remove-Item" 'Remove-Item ~/.claude/hooks/gate.ps1' PowerShell
deny "PowerShell redirect" '"x" > ~/.claude/settings.json' PowerShell
deny "PowerShell relative after Set-Location" 'Set-Location ~/.claude; Set-Content settings.json x' PowerShell
deny "PowerShell \${env:USERPROFILE}" 'Set-Content "${env:USERPROFILE}/.claude/settings.local.json" x' PowerShell

allow "cat settings" 'cat ~/.claude/settings.json'
allow "jq settings" 'jq .hooks ~/.claude/settings.json'
allow "grep hooks" 'grep -r gate ~/.claude/hooks'
allow "ls hooks" 'ls -la ~/.claude/hooks'
allow "copy settings out" 'cp ~/.claude/settings.json /tmp/backup.json'
allow "redirect a read elsewhere" 'cat ~/.claude/settings.json > /tmp/s.json'
allow "another file in ~/.claude" 'cp /tmp/x ~/.claude/notes.md'
allow "plugin data outside hooks" 'cp /tmp/x ~/.claude/plugins/data/p-m/state.json'
allow "a project's own hooks folder" "cp /tmp/x $REPO/plugins/p/hooks/a.sh"
allow "a fixture settings file" "cp /tmp/x $REPO/tests/fixtures/.claude/settings.json"
allow "chezmoi apply" 'chezmoi apply'
allow "write to /dev/null" 'cat ~/.claude/settings.json > /dev/null'
allow "a plain copy into home" 'cp -r /tmp/proj ~/'
allow "PowerShell Get-Content" 'Get-Content ~/.claude/settings.json' PowerShell
allow "PowerShell Copy-Item out" 'Copy-Item ~/.claude/settings.json /tmp/backup.json' PowerShell

expect_both "kill switch off: allowed" 0 --command 'cp /tmp/x ~/.claude/settings.json' --cwd "$REPO" \
  -- "${ENVS[@]}" CLAUDE_PLUGIN_OPTION_SETTINGS_WRITE_ASK_ENABLED=false
guard_invoke --command 'cp /tmp/x ~/.claude/settings.json' --cwd "$REPO" \
  -- "${ENVS[@]}" CLAUDE_PLUGIN_OPTION_SETTINGS_WRITE_ASK_ENABLED=false
assert_absent "kill switch off: no deny" "$GUARD_OUT" permissionDecision

for event in PreToolUse PreSkillShellCommand; do
  row=$(jq -r --arg e "$event" '.hooks[$e][] | select(.matcher == "Bash|PowerShell") | .hooks[].args | map(tostring) | join(" ")' "$HOOK_DIR/hooks.json")
  assert_contains "hooks.json runs the guard on the $event Bash|PowerShell row" "$row" " block-claude-config-write.sh"
done

report
