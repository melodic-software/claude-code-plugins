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
