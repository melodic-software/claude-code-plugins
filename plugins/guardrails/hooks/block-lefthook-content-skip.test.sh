#!/usr/bin/env bash

# test-scope: plugins/guardrails/hooks/block-no-verify.sh plugins/guardrails/hooks/block-no-verify-install.sh plugins/guardrails/hooks/lefthook-content-skip.sh
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"

BNV="$HOOK_DIR/block-no-verify.sh"
LCS="$HOOK_DIR/block-lefthook-content-skip.sh"
PC=guardrails-remote-pre-commit-content
PP=guardrails-remote-pre-push-content

bash_case() { expect "bash: $1" "$3" --hook "$BNV" --command "$2"; }
pwsh_case() { expect "pwsh: $1" "$3" --hook "$BNV" --tool PowerShell --command "$2" --lib lib/powershell/ps-command.sh; }
payload_case() { expect "$1" "$3" --hook "$LCS" --payload "$2"; }

# shellcheck disable=SC2016  # the commands are shell text the guard reads, never expanded here
{
  bash_case "LEFTHOOK_EXCLUDE names the pre-commit scan (blocked)" "LEFTHOOK_EXCLUDE=$PC git commit -m x" 2
  bash_case "LEFTHOOK_EXCLUDE names the pre-push scan in a list (blocked)" "LEFTHOOK_EXCLUDE=lint,$PP git push" 2
  bash_case "export LEFTHOOK_EXCLUDE names a scan (blocked)" "export LEFTHOOK_EXCLUDE=$PC" 2
  bash_case "env LEFTHOOK_EXCLUDE names a scan (blocked)" "env LEFTHOOK_EXCLUDE=$PC lefthook run pre-commit" 2
  bash_case "LEFTHOOK_EXCLUDE scan name split by quotes (blocked)" "LEFTHOOK_EXCLUDE=guardrails-remote-pre-commit-con'tent' git commit -m x" 2
  bash_case "LEFTHOOK_EXCLUDE from a variable (blocked)" 'LEFTHOOK_EXCLUDE="$X" git commit -m x' 2
  bash_case "LEFTHOOK_EXCLUDE from a substitution (blocked)" 'export LEFTHOOK_EXCLUDE=$(cat jobs)' 2
  bash_case "heredoc skip into lefthook-local.yml (blocked)" \
    "cat >>lefthook-local.yml <<'EOF'
pre-commit:
  jobs:
    - name: $PC
      skip: true
EOF" 2
  bash_case "printf skip into .lefthook-local.yaml (blocked)" \
    "printf '%s\n' 'pre-push:' '  jobs:' '    - name: $PP' '      skip: true' >.lefthook-local.yaml" 2
  bash_case "tee skip into .config/lefthook-local.yml (blocked)" "echo '- name: $PP' | tee -a .config/lefthook-local.yml" 2
  bash_case "python writes a scan skip into lefthook-local.yml (blocked)" \
    "python3 -c \"open('lefthook-local.yml','a').write('- name: $PC\n  skip: true\n')\"" 2

  bash_case "normal lefthook run (allowed)" "lefthook run pre-commit" 0
  bash_case "lefthook install (allowed)" "lefthook install" 0
  bash_case "LEFTHOOK_EXCLUDE names another job (allowed)" "LEFTHOOK_EXCLUDE=bash-format-remote-lint git commit -m x" 0
  bash_case "unrelated lefthook-local.yml skip (allowed)" \
    "printf '%s\n' 'pre-commit:' '  jobs:' '    - name: bash-format-remote-lint' '      skip: true' >lefthook-local.yml" 0
  bash_case "read lefthook-local.yml (allowed)" "cat lefthook-local.yml" 0
  bash_case "scan name with no skip vector (allowed)" "grep -n $PC plugins/guardrails/git-hooks/lefthook-remote.yml" 0

  pwsh_case "\$env:LEFTHOOK_EXCLUDE names a scan (blocked)" "\$env:LEFTHOOK_EXCLUDE = '$PC'; git commit -m x" 2
  pwsh_case "\$env:LEFTHOOK_EXCLUDE from a variable (blocked)" '$env:LEFTHOOK_EXCLUDE = $x; git commit -m x' 2
  pwsh_case "Add-Content skip into lefthook-local.yml (blocked)" "Add-Content lefthook-local.yml \"    - name: $PP\`n      skip: true\"" 2
  pwsh_case "\$env:LEFTHOOK_EXCLUDE names another job (allowed)" "\$env:LEFTHOOK_EXCLUDE = 'lint'; lefthook run pre-commit" 0
  pwsh_case "unrelated Add-Content into lefthook-local.yml (allowed)" "Add-Content lefthook-local.yml '    - name: lint'" 0
}

SKIP=$'pre-commit:\n  jobs:\n    - name: '"$PC"$'\n      skip: true\n'
OTHER=$'pre-commit:\n  jobs:\n    - name: bash-format-remote-lint\n      skip: true\n'
mkdir -p "$TEST_TMPDIR/repo/.config"
LOCAL="$TEST_TMPDIR/repo/lefthook-local.yml"

payload_case "Write a scan skip to lefthook-local.yml (blocked)" "$(write_json "$LOCAL" "$SKIP")" 2
payload_case "Write a scan skip to .config/lefthook-local.yaml (blocked)" \
  "$(write_json "$TEST_TMPDIR/repo/.config/lefthook-local.yaml" "${SKIP//$PC/$PP}")" 2
payload_case "Write a scan override to .lefthook-local.toml (blocked)" \
  "$(write_json "$TEST_TMPDIR/repo/.lefthook-local.toml" "[[pre-push.jobs]]
name = \"$PP\"
run = \"true\"")" 2
payload_case "Edit adds a scan skip to lefthook-local.yml (blocked)" "$(edit_json "$LOCAL" "    - name: $PC
      skip: true")" 2
payload_case "Write an unrelated skip to lefthook-local.yml (allowed)" "$(write_json "$LOCAL" "$OTHER")" 0
payload_case "Edit an unrelated lefthook-local.yml (allowed)" "$(edit_json "$LOCAL" "      skip: true")" 0
payload_case "Write a scan name to another file (allowed)" "$(write_json "$TEST_TMPDIR/repo/notes.md" "$SKIP")" 0
payload_case "Write a scan name to lefthook-local.yml.bak (allowed)" "$(write_json "$LOCAL.bak" "$SKIP")" 0

printf '%s' "$SKIP" >"$LOCAL"
payload_case "Edit near an existing scan entry (blocked)" \
  "$(MSYS_NO_PATHCONV=1 jq -n --arg fp "$LOCAL" '{tool_name:"Edit",tool_input:{file_path:$fp,old_string:"      skip: true",new_string:"      skip: true\n      run: \"true\""}}')" 2
payload_case "Edit removes the scan entry (allowed)" \
  "$(MSYS_NO_PATHCONV=1 jq -n --arg fp "$LOCAL" --arg o "    - name: $PC
      skip: true" '{tool_name:"Edit",tool_input:{file_path:$fp,old_string:$o,new_string:""}}')" 0
payload_case "NotebookEdit is out of scope (allowed)" "$(notebook_json "$LOCAL" "$SKIP")" 0

expect "block-no-verify disabled skips the Bash check (allowed)" 0 --hook "$BNV" \
  --command "LEFTHOOK_EXCLUDE=$PC git commit -m x" -- CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED=false
expect "block-no-verify disabled skips the Write check (allowed)" 0 --hook "$LCS" \
  --payload "$(write_json "$LOCAL" "$SKIP")" -- CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED=false

report
