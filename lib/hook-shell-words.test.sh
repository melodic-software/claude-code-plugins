#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-shell-words.sh
source "$LIB_DIR/hook-shell-words.sh"

PASS=0
FAIL=0
ok() {
  PASS=$((PASS + 1))
  printf 'ok: %s\n' "$1"
}
fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL: %s\n' "$*" >&2
}

for es_case in \
  'Bash|FOO=1 sudo /usr/bin/git status|Bash:git' \
  'Bash|sudo -Eu bob BAR=2 /usr/bin/git status|Bash:git' \
  'Bash|/usr/bin/sudo --chdir=/tmp -- git status|Bash:git' \
  'Bash|sudo -u bob|Bash' \
  'Bash|sudo -u|Bash' \
  'Bash|sudo -u root -- rm|Bash:rm' \
  'Bash|/usr/bin/sudo -n rm|Bash:rm' \
  'Bash|sudo -nE rm|Bash:rm' \
  'Bash|sudo -iu root rm -rf /|Bash:rm' \
  'Bash|sudo -Nu root rm|Bash:rm' \
  'Bash|sudo|Bash:sudo' \
  'Bash|sudo --|Bash' \
  'Bash|sudo -n|Bash' \
  'Bash|sudo -u bob |Bash' \
  'Bash|sudo -n "a b"|Bash' \
  'Bash|sudo -D /srv git status|Bash:git' \
  'Bash|sudo FOO=1 git|Bash:git' \
  'Bash|git status|Bash:git' \
  'Bash|sudo git push|Bash:git' \
  'Bash|FOO=1 make all|Bash:make' \
  'Bash|TOKEN="a b" curl x|Bash' \
  'Bash|TOKEN=secret|Bash' \
  'Bash|/usr/bin/env|Bash:env' \
  'Bash||Bash' \
  'PowerShell|git status|PowerShell' \
  'Write||Write'; do
  IFS='|' read -r es_tool es_cmd es_want <<<"$es_case"
  es_to=""
  hook::extract_bash_subject_to es_to "$es_tool" "$es_cmd"
  es_print=$(hook::extract_bash_subject "$es_tool" "$es_cmd")
  if [[ "$es_to" == "$es_want" && "$es_to" == "$es_print" ]]; then
    ok "extract_bash_subject_to matches print form: $es_tool|$es_cmd -> $es_to"
  else
    fail "extract_bash_subject_to [$es_to] vs print [$es_print] want [$es_want] for $es_tool|$es_cmd"
  fi
done
es_to=""
hook::extract_bash_subject_to es_to Bash 'TOKEN="a b" curl x'
if [[ "$es_to" == Bash ]]; then ok "subject: a quoted assignment value never reaches the subject"; else fail "subject leaked: $es_to"; fi
printf -v es_cmd '%*s' 40000 ''
es_to=$(
  ulimit -t 10 2>/dev/null
  hook::extract_bash_subject Bash "FOO=${es_cmd// /a} git status"
)
if [[ "$es_to" == Bash:git ]]; then ok "extract_bash_subject passes a 40000-character assignment within 10 CPU seconds"; else fail "extract_bash_subject long assignment: $es_to"; fi
unset es_case es_tool es_cmd es_want es_to es_print

hook::env_s_split "FOO='a b' \"c\\ d\" --flag"
if [[ "${#HOOK_ENV_S_WORDS[@]}" -eq 3 && "${HOOK_ENV_S_WORDS[0]}" == "FOO=a b" && "${HOOK_ENV_S_WORDS[2]}" == "--flag" ]]; then
  ok "env_s_split parses quoted env -S tokens"
else
  fail "env_s_split: ${HOOK_ENV_S_WORDS[*]}"
fi

if hook::shell_c_operand bash -eu -c 'git status' && [[ "$HOOK_SHELL_C_OPERAND" == "git status" ]]; then
  ok "shell_c_operand extracts bash -c operand"
else
  fail "shell_c_operand failed: ${HOOK_SHELL_C_OPERAND:-}"
fi

if hook::shell_c_operand zsh -o; then
  fail "shell_c_operand unexpectedly matched trailing zsh -o"
else
  ok "shell_c_operand returns 1 cleanly on trailing zsh -o under set -u"
fi

if hook::wsl_operand -d Ubuntu --exec git push --force && [[ "$HOOK_SHELL_C_OPERAND" == "git push --force" ]]; then
  ok "wsl_operand extracts wsl --exec command"
else
  fail "wsl_operand failed: ${HOOK_SHELL_C_OPERAND:-}"
fi

hook::shell_vars_note FOO=bar
hook::shell_vars_note BAZ='$(evil)'
if [[ "${HOOK_SHELL_VARS[FOO]}" == "bar" && "${HOOK_SHELL_VARS[BAZ]}" == '$' ]]; then
  ok "shell_vars_note tracks literal vs dynamic values"
else
  fail "shell_vars_note failed"
fi

if hook::shell_c_operand bash -euo pipefail -c 'git push' && [[ "$HOOK_SHELL_C_OPERAND" == "git push" ]]; then
  ok "shell_c_operand steps over the value of a bundled -o"
else
  fail "shell_c_operand -euo pipefail -c"
fi
if ! hook::shell_c_operand bash -euo pipefail && ((HOOK_SHELL_READS_STDIN)) &&
  ! hook::shell_c_operand bash x.sh && ((! HOOK_SHELL_READS_STDIN)); then
  ok "shell_c_operand tells a shell reading standard input from one running a script"
else
  fail "shell_c_operand HOOK_SHELL_READS_STDIN=$HOOK_SHELL_READS_STDIN"
fi
if hook::shell_c_operand bash +e -c 'git push' && [[ "$HOOK_SHELL_C_OPERAND" == "git push" ]] &&
  hook::shell_c_operand bash +euo pipefail -c 'git push' && [[ "$HOOK_SHELL_C_OPERAND" == "git push" ]] &&
  ! hook::shell_c_operand bash +e && ((HOOK_SHELL_READS_STDIN)) &&
  hook::shell_c_operand zsh -oerrexit -c 'git push' && [[ "$HOOK_SHELL_C_OPERAND" == "git push" ]]; then
  ok "shell_c_operand handles + short flags, bundled +o, and zsh attached -o"
else
  fail "shell_c_operand + flags / zsh -o"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
