#!/usr/bin/env bash

# test-scope: plugins/guardrails/.claude-plugin/plugin.json plugins/guardrails/hooks/hooks.json plugins/guardrails/hooks/command-lex.sh plugins/guardrails/hooks/hook-shell-words.sh
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/block-semicolon-chain.sh"
GUARD_UNDER_TEST="$HOOK"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_BLOCK_SEMICOLON_CHAIN_ENABLED

default=$(jq -r '.userConfig.block_semicolon_chain_enabled.default' "$HOOK_DIR/../.claude-plugin/plugin.json")
assert_eq "plugin.json default matches the script fallback" "false" "$default"
for cmd in 'npm test; git push' 'git add -A; git commit -q -m x' 'cd /tmp/a; git add -A && git commit -qm x' \
  'git status -sb | head -2; git commit -q -m x' 'git log -1 | cat; git push' 'export A=1; git add -A && git commit -qm x'; do
  expect_both "off by default: $cmd" 0 --command "$cmd"
done
export CLAUDE_PLUGIN_OPTION_BLOCK_SEMICOLON_CHAIN_ENABLED=true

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
run_case "semicolon before env -S git push" "npm test; env -vS 'git push'" 2
run_case "semicolon before env -S git status" "npm test; env -S 'git status'" 0
for operand in 'GIT_TRACE=1 # trace' 'GIT_TRACE=1 \c x' '${FOO}'; do
  run_case "semicolon before git push after env -S operand: $operand" "npm test; env -S '$operand' git push" 2
done
run_case "git push in the comment of an env -S operand" "npm test; env -S 'git status # git push'" 0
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
run_case "semicolon carried through git add && git commit" 'npm test; git add -A && git commit -m x' 2
run_case "semicolon carried through cd && git add && git commit" 'npm test; cd repo && git add -A && git commit -m x' 2
run_case "semicolon carried through echo pipe to git commit -F -" 'npm test; echo msg | git commit -F -' 2
run_case "semicolon inside double-quoted command substitution" 'out="$(npm test; git push)"' 2
run_case "semicolon inside unquoted backtick substitution" 'out=`npm test; git push`' 2
run_case "semicolon inside double-quoted backtick substitution" 'out="`npm test; git push`"' 2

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
run_case "if delimiter before then git add && git commit" 'if test -f ok; then git add a && git commit -m ok; fi' 0
run_case "for delimiter before do echo | git commit" 'for f in a b; do echo "$f" | git commit -F -; done' 0
run_case "git commit mentioning escaped backtick semicolon allowed" 'git commit -m "docs: \`npm test; git push\`"' 0
run_case "git commit mentioning single-quoted cmdsubst semicolon allowed" "git commit -m 'out=\"\$(npm test; git push)\"'" 0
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

run_case "echo semicolon git push" 'echo start; git push' 0
run_case "git status semicolon git commit" 'git status; git commit -m x' 0
run_case "literal assignment semicolon git commit" 'W=/tmp/a; git commit -m x' 0
run_case "ls semicolon gh pr ready" 'ls; gh pr ready 5 -R o/r' 0
run_case "several harmless commands before git push" 'W=/tmp/a; echo "$W"; pwd; git push' 0
run_case "harmless commands joined by &&" 'true && : && echo ok; git push' 0
run_case "harmless commands on separate lines" $'echo a\nls -la;\ngit push' 0
run_case "harmless command before git add && git commit" 'echo start; git add -A && git commit -m x' 0
run_case "harmless command before git commit with heredoc" $'echo start; git commit -F - <<EOF\nmsg\nEOF' 0
run_case "harmless command inside a subshell" '(echo start; git push)' 0
run_case "echo to stderr" 'echo start >&2; git push' 0
run_case "quoted > is not a redirection" 'echo "a > b"; git push' 0
run_case "printf without -v" 'printf "%s\n" "$x"; git push' 0
run_case "date with a format" 'date -u +%H:%M; git push' 0
run_case "date -d value" 'date -d yesterday +%F; git push' 0 # portability-ok: command text the hook judges, never run
run_case "cat, head, tail and wc" 'cat a; head -5 a; tail -5 a; wc -l a; git push' 0
run_case "git -C status, git log and git show" 'git -C /r status; git log --oneline -3; git show HEAD; git push' 0
run_case "gh pr view" 'gh pr view 5 --json state --jq ".state"; gh pr merge 5' 0

run_case "build before git push" 'make build; git push' 2
run_case "cd before git commit" 'cd ../other; git commit -m x' 2
run_case "failing command after a harmless one" 'echo ok; npm test; git push' 2
run_case "failing command before a harmless one" 'npm test; echo ok; git push' 2
run_case "failing command on an earlier line" $'npm test\necho ok; git push' 2
run_case "failing command && joined to a harmless one" 'echo ok && npm test; git push' 2
run_case "carry through git add after a failing command" 'npm test; echo ok; git add -A && git commit -m x' 2
run_case "echo redirected to a file" 'echo x > f; git commit -am x' 2
run_case "echo redirected with &>" 'echo x &> f; git commit -am x' 2
run_case "echo redirected with >&file" 'echo x >&2f; git commit -am x' 2
run_case "echo with a variable descriptor" 'echo x {GIT_DIR}>&2; git push' 2
run_case "cat with a heredoc" $'cat <<EOF; git push\n$(npm test)\nEOF' 2
run_case "cat with a process substitution" 'cat <(npm test); git push' 2
run_case "assignment from a command substitution" 'x=$(npm test); git push' 2
run_case "assignment from a quoted command substitution" 'x="$(npm test)"; git push' 2
run_case "echo of a quoted command substitution" 'echo "$(npm test)"; git push' 2
run_case "echo of an escaped dollar and a substitution" 'echo "\$$(npm test)"; git push' 2
run_case "echo of a backtick substitution" 'echo `npm test`; git push' 2
run_case "expansion that assigns" ': "${GIT_DIR:=/tmp/x}"; git push' 2
run_case "arithmetic expansion that assigns" 'echo $((GIT_X=1)); git push' 2
run_case "arithmetic command after a harmless one" 'echo a; ((GIT_X=1)); git push' 2
run_case "pipe into tail" 'npm test | tail -5; git push' 2
run_case "pipe between harmless commands" 'echo a | cat; git push' 2
run_case "pipe out of a subshell" '(echo a) | cat; git push' 2
run_case "git diff --exit-code as a check" 'git diff --exit-code; git push' 2
run_case "git diff --quiet as a check" 'git diff --quiet; git push' 2
run_case "grep as a check" 'grep -q ok log; git push' 2
run_case "gh pr checks as a check" 'gh pr checks 5; gh pr merge 5' 2
for name in PATH HOME IFS ENV BASH_ENV GIT_DIR GH_REPO GITHUB_TOKEN SSH_AUTH_SOCK LD_PRELOAD XDG_CONFIG_HOME DYLD_LIBRARY_PATH; do
  run_case "assignment of $name" "$name=/tmp/x; git push" 2
done
run_case "assignment of GIT_DIR before git commit" 'GIT_DIR=/tmp/x; git commit -m x' 2
run_case "reserved name beside a harmless one" 'W=1 GIT_DIR=/tmp/x; git push' 2
run_case "assignment prefix on a command" 'W=1 npm test; git push' 2
run_case "printf with an escaped percent" 'printf "%d%%\n" 5; git push' 0
run_case "printf %n after an escaped percent" 'printf "%%%n" GIT_DIR; git push' 2
run_case "printf -v" 'printf -v GIT_DIR x; git push' 2
run_case "printf -v after a redirection" 'printf >&2 -v GIT_DIR x; git push' 2
run_case "printf %n assigns a variable" 'printf "abc%n" GIT_DIR; git push' 2
run_case "printf with a format from a variable" 'printf $x GIT_DIR y; git push' 2
run_case "date -s" 'date -s tomorrow; git push' 2
run_case "date with -s in a cluster" 'date -us tomorrow; git push' 2
run_case "date --set" 'date --set=tomorrow; git push' 2
run_case "date with a clock operand" 'date 010100002026; git push' 2
run_case "git -c before status" 'git -c core.fsmonitor=./x status; git push' 2
run_case "git --git-dir before status" 'git --git-dir=/x status; git push' 2
run_case "test before git commit" 'npm test; git commit -m x' 2
run_case "git add -A before git commit" 'git add -A; git commit -m x' 2
run_case "git show --check as a check" 'git show --check; git push' 2
run_case "git log --check as a check" 'git log -1 --check; git push' 2
run_case "git show --check abbreviated" 'git show --che; git push' 2
run_case "git show --exit-code as a check" 'git show --exit-code; git push' 2
run_case "git log --quiet as a check" 'git log -p --quiet; git push' 2
run_case "git status with a format" 'git status --short; git push' 0
run_case "git log --output" 'git log --output=f; git commit -am x' 2
run_case "git log --output abbreviated" 'git log --outp=f; git commit -am x' 2
run_case "git log with an option from a variable" 'git log $x; git commit -am x' 2
run_case "git log with an option from a brace expansion" 'git log {--output=f,-1}; git commit -am x' 2
run_case "path-qualified command name" './echo ok; git push' 2
run_case "function that shadows echo" 'echo() { npm test; }; echo; git push' 2
run_case "harmless command inside bash -c after a failing one" "npm test; bash -c 'echo ok; git push'" 2
run_case "PowerShell harmless command keeps its verdict" 'echo start; git push' 2 PowerShell

ps_err=$(bash "$HOOK" <<<"$(pwsh_command_json 'dotnet test; git push')" 2>&1 || true)
assert_contains "PowerShell refusal includes PS 5.1 fallback hint" "$ps_err" 'if ($?)'

long_word=$(printf 'x%.0s' {1..600})
run_case "semicolon in a substitution after a long quoted run" "echo \"$long_word\$(npm test; git push)\"" 2
run_case "semicolon only inside a long quoted run" "echo \"$long_word; git push\"" 0
run_case "semicolon before git push from a long bare path" "npm test; git -C /$long_word push" 2
run_case "semicolon after a heredoc in a substitution" $'out="$(cat <<\'EOF\'\n)\nEOF\nnpm test; git push)"' 2
run_case "gh options before and after pr" 'npm test; gh -R o/r pr -R o/r create' 2
run_case "semicolon carried through git add with a value option" 'npm test; git --work-tree /w add -A && git push' 2
run_case "git.exe is git" 'npm test; git.exe push' 2 PowerShell

run_case "only the .exe suffix is dropped from git" 'npm test; git.cmd push' 0 PowerShell
run_case "a control word is not a launcher" 'npm test; if git push; then echo ok; fi' 0
run_case "kill switch false disables the guard" 'npm test; git push' 0 Bash \
  CLAUDE_PLUGIN_OPTION_BLOCK_SEMICOLON_CHAIN_ENABLED=false

rc=0
bash "$HOOK" </dev/null >/dev/null 2>&1 || rc=$?
assert_exit "empty stdin is a skip" 0 "$rc"
expect "invalid JSON fails closed" 2 --payload 'not json'
expect "NUL byte fails closed" 2 --payload "$(nul_payload ls ' -la')"
expect "over-length command skips" 0 --command "npm test; git push $(printf 'x%.0s' {1..17000})"

report
