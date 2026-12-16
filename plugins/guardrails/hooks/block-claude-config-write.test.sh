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
# portability-ok: the sed -i is a payload under test, never run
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

deny "cp -r of a folder named .claude into home" 'cp -r /tmp/stage/.claude ~/'
deny "rsync of a folder named .claude into home" 'rsync -a /tmp/stage/.claude ~/'
deny "cp -r of a plugins folder into ~/.claude" 'cp -r /tmp/x/plugins ~/.claude/'
deny "cp -rT onto ~/.claude" 'cp -rT /tmp/x ~/.claude'
# portability-ok: the sed -i is a payload under test, never run
deny "find -exec sed -i from above" "find ~/.claude -name settings.json -exec sed -i 's/a/b/' {} \\;"
deny "find -exec rm from home" 'find ~ -name gate.sh -exec rm {} +'
deny "find with no path after cd" 'cd ~/.claude/hooks && find -type f -delete'
deny "a ? glob in a redirect target" "echo '{}' > ~/.claude/settings.jso?"
deny "a [ ] glob in a cp target" 'cp /tmp/x ~/.claude/hook[s]/gate.sh'
deny "a [ ] glob hiding claude" 'cp /tmp/x ~/.cla[u]de/settings.json'
deny "a * glob over the hooks dir" 'rm ~/.claude/ho*/gate.sh'
deny "pwsh -ExecutionPolicy Bypass -Command" 'pwsh -ExecutionPolicy Bypass -Command "Set-Content ~/.claude/settings.json x"'
deny "pwsh -WorkingDirectory then -Command" 'pwsh -NoProfile -WorkingDirectory /tmp -Command "Remove-Item ~/.claude/hooks/gate.ps1"'
deny "PowerShell Join-Path in parentheses" "Set-Content -Path (Join-Path \$HOME '.claude/settings.json') -Value '{}'" PowerShell
deny "PowerShell Join-Path with three parts" "Set-Content (Join-Path \$HOME '.claude' 'settings.json') x" PowerShell
# portability-ok: a literal Windows path in a PowerShell payload under test, not a regex
deny "PowerShell Join-Path through a variable" '$p = Join-Path $HOME .claude\settings.json; Set-Content $p x' PowerShell
deny "PowerShell Copy-Item -Recurse of a .claude folder" 'Copy-Item /tmp/stage/.claude ~ -Recurse' PowerShell
deny "a dot-dot segment" 'cp /tmp/x ~/work/../.claude/settings.json'
ENVS+=(CLAUDE_CONFIG_DIR="$FAKEHOME/.cc")
deny "a relocated CLAUDE_CONFIG_DIR" 'cp /tmp/x ~/.cc/settings.json'
deny "a relocated CLAUDE_CONFIG_DIR after cd" 'cd ~/.cc/hooks && echo x > gate.sh'
ENVS=(HOME="$FAKEHOME" USERPROFILE="$FAKEHOME")

ln -s "$FAKEHOME/.claude" "$TEST_TMPDIR/link"
deny "a write through an existing symlink" "cp /tmp/x $TEST_TMPDIR/link/settings.json"
deny "a symlink to ~/.claude" 'ln -s ~/.claude /tmp/c'
deny "a hard link to settings" 'ln ~/.claude/settings.json /tmp/s'
deny "brace expansion in a target" 'tee ~/.cl{a,}ude/settings.json < /tmp/x'
deny "a for-loop variable" 'for d in .claude; do cp /tmp/x ~/$d/settings.json; done'
deny "a split command substitution" 'cp /tmp/x "$(echo ~/.cla)ude/settings.json"'
deny "an interpreter splitting the name" "python3 -c \"open(h+'/.cl'+'aude/settings.json','w')\""
deny "cd - back into ~/.claude" 'cd ~/.claude; cd /tmp; cd -; cp /tmp/x settings.json'
deny "popd back into ~/.claude" 'pushd ~/.claude; pushd /tmp; popd; cp /tmp/x settings.json'
deny "CDPATH into ~/.claude" 'export CDPATH=~; cd .claude/hooks; cp /tmp/x gate.sh'
deny "patch on settings" 'patch ~/.claude/settings.json /tmp/p.diff'
deny "sort -o onto settings" 'sort -o ~/.claude/settings.json /tmp/x'
deny "uniq onto a hook" 'uniq /tmp/x ~/.claude/hooks/g.sh'
deny "busybox cp" 'busybox cp /tmp/x ~/.claude/settings.json'
deny "ex editing settings" "ex -sc '%d|x' ~/.claude/settings.json"
deny "git checkout in the hooks dir" 'git -C ~/.claude/hooks checkout -- gate.sh'
deny "installed_plugins.json" 'echo {} > ~/.claude/plugins/installed_plugins.json'
deny "known_marketplaces.json" 'cp /tmp/x ~/.claude/plugins/known_marketplaces.json'
deny "a marketplace clone" 'cp /tmp/x ~/.claude/plugins/marketplaces/m/plugins/guardrails/hooks/hooks.json'
deny "an over-length command naming settings" "$(printf ': %.0s' {1..9000}); cp /tmp/x ~/.claude/settings.json"
deny "PowerShell split string" "Set-Content (\$HOME + '/.cl' + 'aude/settings.json') x" PowerShell
deny "PowerShell symbolic link to ~/.claude" 'New-Item -ItemType SymbolicLink -Path /tmp/c -Target ~/.claude' PowerShell

allow "a PR body that mentions the settings path" 'gh pr create --title t --body "denies cp onto $HOME/.claude/settings.json"'
allow "a commit message that mentions a hook path" 'git commit -m "guard ~/.claude/hooks/gate.sh"'
allow "running a deployed hook with node" 'node ~/.claude/plugins/cache/m/guardrails/7.1.3/hooks/exec-bash.mjs --help'
mkdir -p "$FAKEHOME/.claude/hooks/sub"
ln -s "$FAKEHOME/.claude/hooks/sub" "$TEST_TMPDIR/alias"
deny "a dot-dot after a symlink resolves through the link first" "cp /tmp/x $TEST_TMPDIR/alias/../gate.sh"
deny "a variable target built from a protected prefix" 'D="$(dirname ~/.claude/hooks/x)"; cp /tmp/x "$D/gate.sh"'
mkdir -p "$TEST_TMPDIR/norealpath"
printf '#!/bin/sh\nexit 1\n' >"$TEST_TMPDIR/norealpath/realpath"
chmod +x "$TEST_TMPDIR/norealpath/realpath"
ENVS+=(PATH="$TEST_TMPDIR/norealpath:$PATH")
deny "a write through a symlink without realpath -m" "cp /tmp/x $TEST_TMPDIR/link/settings.json"
deny "a dot-dot after a symlink without realpath -m" "cp /tmp/x $TEST_TMPDIR/alias/../gate.sh"
ENVS=(HOME="$FAKEHOME" USERPROFILE="$FAKEHOME")
ln -s "$TEST_TMPDIR/loopb" "$TEST_TMPDIR/loopa"
ln -s "$TEST_TMPDIR/loopa" "$TEST_TMPDIR/loopb"
ENVS+=(PATH="$TEST_TMPDIR/norealpath:$PATH")
deny "a symlink loop it cannot resolve fails closed" "cp /tmp/x $TEST_TMPDIR/loopa/gate.sh"
ENVS=(HOME="$FAKEHOME" USERPROFILE="$FAKEHOME")
allow "a write to an unknown variable when claude is only mentioned" 'echo "ask claude" > "$OUT"'
allow "a tool named claude writing to an unknown variable" 'claude --version > "$OUT"'
allow "a plain tar extract in the project" 'tar -xf /tmp/x.tar'
allow "a tar extract into the project" 'tar -xf /tmp/x.tar -C .'
allow "a contents copy into the project" 'cp -r /tmp/src/. .'
allow "an unzip into the project" 'unzip /tmp/x.zip -d .'
allow "git reset in the project" "git -C $REPO reset --keep"
allow "git rm --cached in the project" "git -C $REPO rm -r --cached x"
allow "rm -rf * in the project" 'rm -rf *'
allow "find -exec cp copying out" 'find . -exec cp {} /tmp/out/ \;'
allow "find -name filter -delete in the project" "find . -name '*.pyc' -delete"
deny "find -exec cp onto found files" 'find ~/.claude -name gate.sh -exec cp /tmp/x {} \;'
deny "find -name settings.json -delete from the project" 'find . -name settings.json -delete'
allow "git log in the hooks dir" 'git -C ~/.claude/hooks log --oneline'
allow "chezmoi apply of a managed hook" 'chezmoi apply ~/.claude/hooks/gate.sh'
allow "head of settings" 'head -5 ~/.claude/settings.json'
allow "diff of settings" 'diff ~/.claude/settings.json /tmp/s.json'
allow "tar backup of ~/.claude with -C" 'tar -czf /tmp/b.tgz -C ~ .claude'
allow "tar backup of the hooks dir" 'tar -cf /tmp/h.tar -C ~/.claude hooks'
allow "a quoted project hooks folder" "cp /tmp/x \"$REPO/plugins/p/hooks/a.sh\""
allow "a quoted plain copy into home" 'cp -r /tmp/proj "$HOME/"'
allow "find -exec grep under ~/.claude" "find ~/.claude -name '*.json' -exec grep -l hooks {} +"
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
