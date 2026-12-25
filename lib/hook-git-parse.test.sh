#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-git-parse.sh
source "$LIB_DIR/hook-git-parse.sh"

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

if hook::git_is_bin "/usr/bin/git" && hook::git_is_bin "C:\\Program Files\\Git\\cmd\\git.exe" && ! hook::git_is_bin "gitk"; then
  ok "git_is_bin identifies git executables"
else
  fail "git_is_bin failed"
fi

hook::git_invocation env -C /repo FOO=1 sudo -u root git -c alias.co=checkout co main
if [[ "$HOOK_GITINV_SUB" == "co" && "$HOOK_GITINV_ALIAS_TERM" == "inline" && "${HOOK_GITINV_ALIAS_EXPS[0]}" == "checkout" && "${HOOK_GITINV_WRAPPER_DIRS[*]}" == "/repo" ]]; then
  ok "git_invocation resolves wrappers, -C dirs, and inline alias"
else
  fail "git_invocation: sub=$HOOK_GITINV_SUB term=$HOOK_GITINV_ALIAS_TERM dirs=${HOOK_GITINV_WRAPPER_DIRS[*]}"
fi

hook::git_invocation sudo --chroot /mnt -- git status
if [[ "$HOOK_GITINV_SUB" == "status" && "$HOOK_GITINV_GI" -eq 4 ]]; then
  ok "git_invocation skips sudo --chroot arg and stops options at --"
else
  fail "git_invocation sudo --chroot/--: gi=$HOOK_GITINV_GI sub=$HOOK_GITINV_SUB"
fi

hook::git_invocation sudo -iu root git status
if [[ "$HOOK_GITINV_SUB" == "status" && "$HOOK_GITINV_GI" -eq 3 ]]; then
  ok "git_invocation skips sudo -iu flag+arg"
else
  fail "git_invocation sudo -iu: gi=$HOOK_GITINV_GI sub=$HOOK_GITINV_SUB"
fi

launched() {
  local label="$1" expected="$2"
  shift 2
  hook::git_resolve_index "$@" || true
  local got="gi=$HOOK_GIT_RESOLVED_GI stop=$HOOK_GIT_RESOLVED_STOP kind=$HOOK_GIT_RESOLVED_TEXT_KIND text=$HOOK_GIT_RESOLVED_TEXT"
  if [[ "$got" == "$expected" ]]; then ok "$label"; else fail "$label: $got"; fi
}
launched "a launcher's option values are not its command" "gi=4 stop=-1 kind= text=" stdbuf -o L -eL git push
launched "a launcher's operand is not its command" "gi=3 stop=-1 kind= text=" taskset -c 0-3 git push
launched "the command a launcher runs is recorded when it is not git" "gi=-1 stop=2 kind= text=" timeout 60 bash -c 'git push'
launched "su -c gives shell text" "gi=-1 stop=-1 kind=shell text=git push" su - bob -c 'git push'
launched "eval gives its joined words and still resolves git" "gi=1 stop=-1 kind=eval text=git push " eval git push

if hook::git_subcommand_ignores_alias status && ! hook::git_subcommand_ignores_alias co; then
  ok "git_subcommand_ignores_alias distinguishes builtins from aliases"
else
  fail "git_subcommand_ignores_alias failed"
fi

eff=""
HOOK_EFFECTIVE_BASE="/repo" hook::git_effective_dir_to eff -C sub -C leaf
if [[ "$eff" == "/repo/sub/leaf" ]]; then ok "git_effective_dir_to chains -C directories"; else fail "git_effective_dir_to: $eff"; fi

hook::reset_analysis_state
if hook::git_alias_admit git co && ! hook::git_alias_admit git co; then
  ok "git_alias_admit deduplicates repeated alias visits"
else
  fail "git_alias_admit failed"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
