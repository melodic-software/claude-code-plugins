#!/usr/bin/env bash
# test-scope: lib/hook-git.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-git.sh
source "$LIB_DIR/hook-git.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
WORK="$(cd -P "$WORK" && pwd)"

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

R="$WORK/repo"
mkdir -p "$R/sub"
git -c init.defaultBranch=main init -q "$R"
printf '*.log\n' >"$R/.gitignore"
printf 'tracked\n' >"$R/sub/a.sh"
printf 'ignored\n' >"$R/sub/b.log"
git -C "$R" -c user.name=t -c user.email=t@example.invalid add .gitignore sub/a.sh
git -C "$R" -c user.name=t -c user.email=t@example.invalid commit -qm init

if hook::in_git_working_tree "$R/sub" && ! hook::in_git_working_tree "$WORK"; then
  ok "in_git_working_tree detects git worktree vs non-git dir"
else
  fail "in_git_working_tree failed"
fi

root_found="" non_root=""
hook::repo_root_to root_found "$R/sub"
if [[ "$root_found" == "$(cd -P "$R" && pwd)" && "$HOOK_REPO_ROOT_UNRESOLVED" -eq 0 ]]; then
  ok "repo_root_to resolves repository root"
else
  fail "repo_root_to: $root_found (unresolved=$HOOK_REPO_ROOT_UNRESOLVED)"
fi

if hook::repo_root_to non_root "$WORK/missing/.claude" 2>/dev/null; then
  fail "repo_root_to should return 1 outside git repo"
elif [[ "$non_root" == "$WORK/missing" && "$HOOK_REPO_ROOT_UNRESOLVED" -eq 1 ]]; then
  ok "repo_root_to strips .claude fallback outside git repo"
else
  fail "repo_root_to fallback: $non_root"
fi

if hook::gitignored_out_of_scope "false" "$R/sub/b.log" && ! hook::gitignored_out_of_scope "false" "$R/sub/a.sh" && ! hook::gitignored_out_of_scope "true" "$R/sub/b.log"; then
  ok "gitignored_out_of_scope respects gitignore and opt-in flag"
else
  fail "gitignored_out_of_scope failed"
fi

if (
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.name GIT_CONFIG_VALUE_0=kept
  hook::git_untrusted_env
  [[ "$(git -C "$R" config --get user.name)" == "kept" && "$(git -C "$R" config --get core.hooksPath)" == "/dev/null" ]]
); then ok "git_untrusted_env appends untrusted overrides"; else fail "git_untrusted_env failed"; fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
