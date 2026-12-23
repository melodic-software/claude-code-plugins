#!/usr/bin/env bash
# test-scope: lib/hook-git.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-git.sh
source "$LIB_DIR/hook-git.sh"

WORK="$(mktemp -d)" || exit 2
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
expected_root="$(cd -P "$R" && (pwd -W 2>/dev/null || pwd) )"
if [[ "$root_found" == "$expected_root" && "$HOOK_REPO_ROOT_UNRESOLVED" -eq 0 ]]; then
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
  hooks_path="$(git -C "$R" config --get core.hooksPath)"
  [[ "$(git -C "$R" config --get user.name)" == "kept" && ("$hooks_path" == "/dev/null" || (("${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin*) && "$hooks_path" == "nul")) ]]
); then ok "git_untrusted_env appends untrusted overrides"; else fail "git_untrusted_env failed"; fi

GI_ROOT="$WORK/gi"
GREPO="$GI_ROOT/grepo"
mkdir -p "$GREPO/.work" "$GREPO/src"
git -C "$GREPO" init -q
git -C "$GREPO" config core.excludesFile /dev/null
git -C "$GREPO" config user.email t@t.t
git -C "$GREPO" config user.name t
printf '.work/\n*.gen.sh\n' >"$GREPO/.gitignore"
printf 'x\n' >"$GREPO/.work/scratch.sh"
printf 'x\n' >"$GREPO/src/plain.sh"
printf 'x\n' >"$GREPO/src/tracked.gen.sh"
git -C "$GREPO" add -f src/tracked.gen.sh
git -C "$GREPO" commit -q -m init

if hook::file_is_gitignored "$GREPO/.work/scratch.sh"; then
  ok "gitignored: ignored untracked file reads as ignored"
else
  fail "gitignored: .work/scratch.sh did not read as ignored"
fi
if ! hook::file_is_gitignored "$GREPO/src/tracked.gen.sh"; then
  ok "gitignored: tracked file matching ignore pattern reads as not ignored"
else
  fail "gitignored: tracked file read as ignored"
fi
if ! hook::file_is_gitignored "$GREPO/src/plain.sh"; then
  ok "gitignored: ordinary file reads as not ignored"
else
  fail "gitignored: src/plain.sh read as ignored"
fi

NOREPO="$GI_ROOT/norepo"
mkdir -p "$NOREPO"
printf 'x\n' >"$NOREPO/loose.sh"
if ! hook::file_is_gitignored "$NOREPO/loose.sh" && ! hook::file_is_gitignored "$GI_ROOT/missing-dir/gone.sh"; then
  ok "gitignored: non-repo and vanished dir fail toward acting (not ignored)"
else
  fail "gitignored: non-repo or vanished dir read as ignored"
fi

OTHER="$GI_ROOT/other"
mkdir -p "$OTHER"
git -C "$OTHER" init -q
if (GIT_DIR="$OTHER/.git" GIT_WORK_TREE="$OTHER" hook::file_is_gitignored "$GREPO/.work/scratch.sh"); then
  ok "gitignored: inherited GIT_DIR/GIT_WORK_TREE is cleared (still ignored)"
else
  fail "gitignored: inherited GIT_DIR/GIT_WORK_TREE decided the answer"
fi

FSM="$GI_ROOT/fsm"
git -C "$GI_ROOT" clone -q "$GREPO" "$FSM" 2>/dev/null
printf '.work/\n' >"$FSM/.gitignore"
mkdir -p "$FSM/.work"
printf '#!/bin/sh\ntouch "%s"\n' "$GI_ROOT/fsm-ran" >"$GI_ROOT/fsm.sh"
chmod +x "$GI_ROOT/fsm.sh"
FSM_HOOK="$GI_ROOT/fsm.sh"
command -v cygpath >/dev/null 2>&1 && FSM_HOOK=$(cygpath -m "$FSM_HOOK")
printf '[core]\n\tfsmonitor = %s\n' "$FSM_HOOK" >"$GI_ROOT/fsm-include"
git -C "$FSM" config core.fsmonitor "$FSM_HOOK"
git -C "$FSM" config include.path "$GI_ROOT/fsm-include"
if hook::file_is_gitignored "$FSM/.work/x.sh" && [[ ! -e "$GI_ROOT/fsm-ran" ]]; then
  ok "gitignored: planted core.fsmonitor via include.path never runs, answer still comes back"
else
  fail "gitignored: planted core.fsmonitor ran or ignored file read as not ignored"
fi
git -C "$FSM" check-ignore -q -- .work/x.sh >/dev/null 2>&1
if [[ -e "$GI_ROOT/fsm-ran" ]]; then
  ok "gitignored fixture: plain git check-ignore runs planted fsmonitor"
else
  fail "gitignored fixture: planted fsmonitor never fires"
fi

if hook::gitignored_out_of_scope "false" "$GREPO/.work/scratch.sh" &&
  ! hook::gitignored_out_of_scope "true" "$GREPO/.work/scratch.sh" &&
  hook::gitignored_out_of_scope "yes; rm -rf /" "$GREPO/.work/scratch.sh" &&
  ! hook::gitignored_out_of_scope "false" "$GREPO/src/plain.sh"; then
  ok "gitignored_out_of_scope: opt-in true/false/garbage fail closed properly"
else
  fail "gitignored_out_of_scope failed"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
