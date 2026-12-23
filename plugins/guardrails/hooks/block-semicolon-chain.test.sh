#!/usr/bin/env bash

# shellcheck disable=SC2016  # command strings are literal test input, never expanded here
# test-scope: plugins/guardrails/.claude-plugin/plugin.json plugins/guardrails/hooks/hooks.json
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/block-semicolon-chain.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_BLOCK_SEMICOLON_CHAIN_ENABLED

default=$(jq -r '.userConfig.block_semicolon_chain_enabled.default' "$HOOK_DIR/../.claude-plugin/plugin.json")
assert_eq "plugin.json default matches the script fallback" "true" "$default"

run_case() {
  local label="$1" command="$2" expected="$3" tool="${4:-Bash}"
  shift 4 2>/dev/null || shift 3
  local payload rc_d=0 rc_r=0 out_d out_r
  payload=$(jq -n --arg t "$tool" --arg c "$command" '{tool_name:$t,tool_input:{command:$c}}')
  out_d=$(env "$@" bash "$HOOK" <<<"$payload" 2>&1) || rc_d=$?
  out_r=$(env "$@" bash "$HOOK_DIR/run-guards.sh" block-semicolon-chain.sh <<<"$payload" 2>&1) || rc_r=$?
  assert_eq "$label (direct, dispatched)" "$expected $expected" "$rc_d $rc_r"
  if ((expected == 2)); then
    assert_contains "$label -> advises &&" "$out_d" '&&'
    assert_contains "$label -> says BLOCKED" "$out_d" 'BLOCKED:'
    assert_contains "$label -> dispatched says BLOCKED" "$out_r" 'BLOCKED:'
  fi
}

run_case "lint then semicolon git commit" 'npm run lint; git commit -m "fix: bug"' 2
run_case "tests then semicolon git push" 'npm test; git push origin main' 2
run_case "git add semicolon git commit" 'git add -A; git commit -m "feat: add guard"' 2
run_case "git commit amend semicolon git push" 'git commit --amend --no-edit; git push --force-with-lease' 2
run_case "git push semicolon gh pr create" 'git push -u origin feat/x; gh pr create --title "feat: x" --body "ok"' 2
run_case "tests semicolon gh pr merge" 'pytest; gh pr merge 42 --squash' 2
run_case "tests semicolon gh pr edit" 'npm test; gh pr edit 12 --add-label ready' 2
run_case "cd semicolon git commit" 'cd /some/repo; git commit -F msg.txt' 2
run_case "semicolon before git -C commit" 'npm test; git -C /abs/repo commit -m "ok"' 2
run_case "semicolon before git -c push" 'npm test; git -c push.default=simple push' 2
run_case "semicolon before env-prefixed git push" 'make check; GIT_TRACE=1 git push' 2
run_case "semicolon before 2>&1 redirection then git push" 'npm test; 2>&1 git push' 2
run_case "semicolon before spaced 2> redirection then git push" 'npm test; 2> /dev/null git push' 2
run_case "semicolon before &>/dev/null redirection then git commit" 'npm test; &>/dev/null git commit -m ok' 2
run_case "semicolon before sudo/command/timeout git push" 'make test; timeout 30 git push origin main' 2
run_case "semicolon before sudo -n git push" 'npm test; sudo -n git push' 2
run_case "semicolon before doas -n git push" 'npm test; doas -n git push' 2
run_case "semicolon before nice -n 10 git push" 'npm test; nice -n 10 git push' 2
run_case "semicolon before gh -R pr create" 'git push; gh -R org/repo pr create --fill' 2
run_case "semicolon followed by newline then git push" $'npm test;\ngit push origin main' 2
run_case "semicolon followed by comment then git push" $'npm test; # push anyway\ngit push' 2
run_case "chained && then semicolon before git push" 'npm run build && npm test; git push' 2
run_case "inside subshell semicolon before git push" '(npm test; git push)' 2
run_case "inside brace group semicolon before git push" '{ npm test; git push; }' 2
run_case "inside for loop body semicolon before git push" 'for x in a b; do npm test; git push; done' 2
run_case "inside if branch semicolon before git commit" 'if true; then npm test; git commit -m ok; fi' 2
run_case "after done closer semicolon before git push" 'for x in a; do npm test; done; git push' 2
run_case "after fi closer semicolon before git commit" 'if npm test; then echo ok; fi; git commit -m ok' 2
run_case "after brace closer semicolon before git push" '{ npm test; }; git push' 2
run_case "semicolon before subshell (git push)" 'npm test; (git push)' 2
run_case "semicolon after here-string <<<" $'cat <<<"hello"\nnpm test; git push' 2
run_case "PowerShell trailing backslash before semicolon git push" 'cd C:\repo\; git push' 2 PowerShell
run_case "inside bash -c semicolon before git push" "bash -c 'npm test; git push'" 2
run_case "inside bash -euo pipefail -c semicolon before git push" "bash -euo pipefail -c 'npm test; git push'" 2
run_case "inside bash -xc semicolon before git push" "bash -xc 'npm test; git push'" 2
run_case "PowerShell command semicolon git push" 'dotnet test; git push origin main' 2 PowerShell
run_case "PowerShell command capture assignment semicolon git push" '$out = dotnet test; git push' 2 PowerShell
run_case "PowerShell command capture assignment semicolon git commit" '$r = npm test; git commit -m x' 2 PowerShell
run_case "PowerShell single-word unquoted command capture semicolon git push" '$r = build; git push' 2 PowerShell
run_case "PowerShell command semicolon call-operator & git push" 'dotnet test; & git push' 2 PowerShell
run_case "PowerShell command semicolon call-operator & quoted git push" 'dotnet test; & "git" push' 2 PowerShell
run_case "PowerShell command semicolon gh pr create" 'git push; gh pr create --fill' 2 PowerShell

run_case "safe && chain before git commit" 'npm run lint && git commit -m "fix: ok"' 0
run_case "safe && chain before git push" 'git commit -m "fix: ok" && git push origin feat' 0
run_case "safe && chain before gh pr create" 'git push -u origin feat && gh pr create --fill' 0
run_case "plain git commit alone" 'git commit -m "fix: solo"' 0
run_case "plain git push alone" 'git push origin main' 0
run_case "plain gh pr view alone" 'gh pr view 42' 0
run_case "newline without semicolon" $'npm test\ngit push origin main' 0
run_case "semicolon inside double-quoted commit message" 'git commit -m "fix a; fix b; git push"' 0
run_case "semicolon inside single-quoted commit message" "git commit -m 'fix a; git push'" 0
run_case "semicolon inside ANSI-C quoted arg" "git commit -m \$'a; git push'" 0
run_case "semicolon inside awk script before && git commit" "awk '{a=1; b=2; print a, b}' file.txt && git commit -m ok" 0
run_case "semicolon inside sed script before && git push" "sed 's/a/b/; s/c/d/' file.txt && git push" 0
run_case "semicolon inside jq filter before && gh pr view" "jq '.a; .b' data.json && gh pr view 1" 0
run_case "semicolon inside python -c before && git commit" 'python3 -c "import sys; sys.exit(0)" && git commit -m ok' 0
run_case "for loop delimiter before do git commit" 'for f in a b; do git commit -m "$f"; done' 0
run_case "if delimiter before then git commit" 'if test -f ok; then git commit -m ok; fi' 0
run_case "while delimiter before do git status" 'while read -r l; do git status; done' 0
run_case "C-style for arithmetic semicolons" 'for ((i=0; i<3; i++)); do echo "$i"; done && git push' 0
run_case "case terminators ;; around git commands" 'case "$x" in a) git commit -m a;; b) git push;; esac' 0
run_case "escaped semicolon in find -exec" 'find . -name "*.sh" -exec echo {} \; && git commit -m ok' 0
run_case "semicolon inside quoted heredoc" "cat <<'EOF'
npm test; git push
EOF" 0
run_case "commit message via \$(cat <<EOF) quoting npm test; git push" 'git commit -m "$(cat <<'\''EOF'\''
docs: explain "npm test; git push" hazard
EOF
)"' 0
run_case "semicolon before non-git/gh command then && git push" 'rm -f old.log; npm test && git push' 0
run_case "semicolon before git status (not commit/push)" 'echo hi; git status' 0
run_case "semicolon before command -v git lookup allowed" 'npm test; command -v git' 0
run_case "semicolon before command -p git push blocked" 'npm test; command -p git push' 2
run_case "semicolon before git diff (not commit/push)" 'echo hi; git diff --stat' 0
run_case "semicolon before gh issue list (not gh pr)" 'echo hi; gh issue list' 0
run_case "semicolon before read-only gh pr view allowed" 'echo hi; gh pr view 42' 0
run_case "semicolon before read-only gh pr list allowed" 'echo hi; gh pr list' 0
run_case "semicolon before read-only gh pr checks allowed" 'echo hi; gh pr checks 42' 0
run_case "semicolon before read-only gh pr diff allowed" 'echo hi; gh pr diff 42' 0
run_case "semicolon before read-only gh pr status allowed" 'echo hi; gh pr status' 0
run_case "brace group with single git commit" '{ git commit -m ok; }' 0
run_case "PowerShell pure env assignment semicolon git commit" '$env:GIT_EDITOR="true"; git commit --amend --no-edit' 0 PowerShell
run_case "PowerShell pure spaced assignment semicolon git push" '$env:FOO = "bar"; git push' 0 PowerShell
run_case "PowerShell && chain with call-operator & git push" 'dotnet test && & git push' 0 PowerShell

ps_err=$(bash "$HOOK" <<<"$(pwsh_command_json 'dotnet test; git push')" 2>&1 || true)
assert_contains "PowerShell refusal includes PS 5.1 fallback hint" "$ps_err" 'if ($?)'

run_case "git add between semicolon and && git commit" 'npm test; git add -A && git commit -m x' 2
run_case "cd and git -C add between semicolon and && git push" 'npm test; cd pkg && git -C . add x && git push' 2
run_case "producer piped into git commit after semicolon" 'npm test; echo msg | git commit -F -' 2
run_case "any producer piped into git commit after semicolon" 'npm test; make-msg | git commit -F -' 2
run_case "setup then subshell after semicolon" 'npm test; (git add -A && git commit -m x)' 2
run_case "real check between semicolon and && git push allowed" 'rm -f x; npm test && git push' 0
run_case "setup then real check then && git push allowed" 'rm -f x; cd pkg && npm test && git push' 0
run_case "check piped to a log then && git push allowed" 'rm -f x; npm test | cat && git push' 0
run_case "setup then || git push allowed" 'npm test; echo x || git push' 0
run_case "then-branch setup && git commit allowed" 'if test -f x; then git add -A && git commit -m x; fi' 0
run_case "loop-body setup && git commit allowed" 'for f in a b; do git add "$f" && git commit -m "$f"; done' 0
run_case "newline after semicolon setup ends the carry" $'npm test; git add -A\ngit commit -m x' 0
run_case "semicolon in a double-quoted substitution" 'out="$(npm test; git push)"' 2
run_case "semicolon in quoted backticks" 'out="`npm test; git push`"' 2
run_case "semicolon in bare backticks" 'out=`npm test; git push`' 2
run_case "&& in a double-quoted substitution allowed" 'out="$(npm test && git push)"; echo "$out"' 0
run_case "escaped backticks in a commit message allowed" 'git commit -m "docs: \`npm test; git push\` is refused"' 0

run_case "kill switch false disables the guard" 'npm test; git push' 0 Bash \
  CLAUDE_PLUGIN_OPTION_BLOCK_SEMICOLON_CHAIN_ENABLED=false

rc=0
bash "$HOOK" </dev/null >/dev/null 2>&1 || rc=$?
assert_exit "empty stdin is a skip" 0 "$rc"
rc=0
bash "$HOOK" <<<'not json' >/dev/null 2>&1 || rc=$?
assert_exit "invalid JSON fails closed" 2 "$rc"
guard_invoke --hook "$HOOK" --payload "$(jq -n '{tool_name:"Bash",tool_input:{command:"ls\u0000 -la"}}')"
assert_exit "NUL byte fails closed" 2 "$GUARD_RC"
rc=0
bash "$HOOK" <<<"$(command_json "npm test; git push $(printf 'x%.0s' {1..17000})")" >/dev/null 2>&1 || rc=$?
assert_exit "over-length command skips" 0 "$rc"

report
