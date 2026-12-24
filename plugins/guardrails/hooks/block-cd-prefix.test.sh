#!/usr/bin/env bash

# shellcheck disable=SC2016  # command strings are literal test input, never expanded here
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/.claude-plugin/plugin.json
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GUARD_UNDER_TEST="$HOOK_DIR/block-cd-prefix.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
export CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED=true

REASON='BLOCKED: drop the leading `cd <dir>`; give each git call `-C <abs path of its repo>` (a git call that already has -C needs no cd) and use absolute paths for everything else; for a multi-line commit message, pass it on stdin with `git -C <abs path> commit -F - --cleanup=verbatim` and a quoted heredoc, not a message file.'
REASON_WRITE='Write to an absolute path, and run the command with its own directory option (for example `make -C <abs path>`) or an absolute path instead of `cd`'
NL=$'\n'

deny_with() {
  local reason="$1" label="$2" command="$3" via
  shift 3
  for via in direct dispatched; do
    guard_invoke --via "$via" --command "$command" --cwd /srv/work/elsewhere "$@"
    assert_exit "$label ($via)" 2 "$GUARD_RC"
    assert_contains "$label ($via): reason" "$GUARD_ERR" "$reason"
  done
}

deny() { deny_with "$REASON" "$@"; }

deny_write() { deny_with "$REASON_WRITE" "$@"; }

allow() {
  local label="$1" command="$2"
  shift 2
  expect_both "$label" 0 --command "$command" "$@"
}

deny "cd X && git status" 'cd X && git status'
deny "cd X; git commit -F f" 'cd X; git commit -F f'
deny "cd X && git commit -F msg.txt" 'cd X && git commit -F msg.txt'
deny "cd then a newline then git" "cd /repo${NL}git status"
deny "a tab after cd" $'cd\tX && git status'
deny "absolute cd operand" 'cd /srv/work/repo && git log --oneline'
deny "double-quoted operand with a space" 'cd "/srv/work/my repo" && git status'
deny "single-quoted operand" "cd '/srv/work/repo' && git status"
deny "git after an unrelated segment" 'cd X && npm ci && git add -A'
deny "git with an env prefix" 'cd X && GIT_PAGER=cat git log'
deny "git by path" 'cd X && /usr/bin/git status'
deny "heredoc commit message" "cd X && git commit -F - <<'EOF'${NL}subject${NL}EOF"
deny_write "write to a relative path" 'cd X && make > build.log'
deny_write "append to a relative path" 'cd X; npm test >> out/test.log 2>&1'
deny "git writing to a relative path keeps the git reason" 'cd X && git log > out.txt'
deny "write then git keeps the git reason" 'cd X && make > build.log && git status'
deny "append then git keeps the git reason" 'cd X; npm test >> out/test.log; git add -A'
deny "git then a write keeps the git reason" 'cd X && git status && make > build.log'
deny "cd to a cwd that differs" 'cd /srv/work/repo && git status' --cwd /srv/work/other
deny "cd then git with no -C" 'cd /tmp && git log -1'
deny "git -C ." 'cd /tmp && git -C . log -1'
deny "git -C with a relative path" 'cd /tmp && git -C rel log'
deny "git -C with a variable" 'cd /tmp && git -C "$w" log'
deny "git -C with a substitution" 'cd /tmp && git -C "$(pwd)" log'
deny "git -C with a variable inside an absolute path" 'cd /tmp && git -C /srv/$sub log'
deny "git -C with a quoted ~/, which does not expand" 'cd /tmp && git -C "~/repo" log'
deny "git -C with an escaped ~/, which does not expand" 'cd /tmp && git -C \~/repo log'
deny "git -C with no operand" 'cd /tmp && git -C'
deny "a later relative -C" 'cd /tmp && git -C /abs -C rel log'
deny "-C after the subcommand is not a directory" 'cd /tmp && git log -C /abs'
deny "-c takes the -C as its value" 'cd /tmp && git -c -C /abs log'
deny "absolute -C, then git with no -C" 'cd /tmp && git -C /abs log && git status'
deny_write "absolute -C writing to a relative path" 'cd /tmp && git -C /abs log > out.txt'

allow "cd . && git status" 'cd . && git status'
allow "cd ./ && git status" 'cd ./ && git status'
allow "git -C X status" 'git -C X status'
allow "git -C with an absolute path" 'git -C /srv/work/repo commit -F /tmp/msg.txt'
allow "the stdin commit form the reason names" "git -C /srv/work/repo commit -F - --cleanup=verbatim <<'EOF'${NL}subject${NL}EOF"
allow "cd to the payload cwd" 'cd /srv/work/repo && git status' --cwd /srv/work/repo
allow "cd to the payload cwd, trailing slash" 'cd /srv/work/repo/ && git status' --cwd /srv/work/repo
allow "cd then git -C with an absolute path" 'cd /tmp && git -C /abs/repo log -1'
allow "cd then git -C with ~/" 'cd /tmp && git -C ~/repo status'
allow "cd then git -C with a quoted absolute path" 'cd /tmp && git -C "/srv/my repo" status'
allow "cd then git -C with a drive path" 'cd /tmp && git -C C:/repo status'
allow "cd then git -C with a backslash drive path" "cd /tmp && git -C 'C:\\repo' status"
allow "cd then git -C after -c" 'cd /tmp && git -c core.pager=cat -C /abs log'
allow "cd then git by path with an absolute -C" 'cd /tmp && /usr/bin/git -C /abs status'
allow "cd then every git call with an absolute -C" 'cd /tmp && git -C /a fetch && git -C /b log'
allow "cd then an absolute -C writing to an absolute path" 'cd /tmp && git -C /abs log > /tmp/out.txt'
allow "cd then no git and no write" 'cd X && npm test'
allow "cd then absolute writes and an fd dup" 'cd X && npm test > /tmp/out.log 2>&1'
allow "cd then a write to /dev/null" 'cd X && make >/dev/null'
allow "cd then a write under a variable" 'cd X && make > "$TMPDIR/build.log"'
allow "cd then a quoted >" 'cd X && echo "a > b"'
allow "cd then git inside quotes" 'cd X && echo "git status"'
allow "cd joined by ||" 'cd X || git status'
allow "cd piped" 'cd X | git status'
allow "cd not first" 'git status && cd X && git log'
allow "cd in quoted text" 'echo "cd X && git status"'
allow "cd with no operand" 'cd && git status'
allow "cdk is not cd" 'cdk deploy && git status'
allow "plain git" 'git status'
allow "PowerShell tool" 'cd X; git status' --tool PowerShell

expect_both "kill switch off: allowed" 0 --command 'cd X && git status' \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED=false
expect_both "unset is off: allowed" 0 --command 'cd X && git status' \
  -- -u CLAUDE_PLUGIN_OPTION_BLOCK_CD_PREFIX_ENABLED

row=$(jq -r '.hooks.PreToolUse[] | select(.matcher == "Bash|PowerShell") | .hooks[] | ([.command // ""] + (.args // [])) | map(tostring) | join(" ")' "$HOOK_DIR/hooks.json")
assert_contains "hooks.json runs the guard on the Bash|PowerShell row" "$row" " block-cd-prefix.sh"
assert_eq "plugin.json declares the kill switch, default off" "false" \
  "$(jq -r '.userConfig.block_cd_prefix_enabled.default' "$HOOK_DIR/../.claude-plugin/plugin.json")"

report
