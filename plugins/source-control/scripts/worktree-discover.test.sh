#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DISCOVER="$SCRIPT_DIR/worktree-discover.sh"

FAILED=0
CASE_NUM=0
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

command -v git >/dev/null 2>&1 || skip_suite "git not available"

T="$(native_mktemp_dir)" || exit 2
trap 'rm -rf "$T"' EXIT
FOUR_LEVELS_THE_FALLBACK_SEARCHES=empty/3/2/1
UNRELATED="$T/$FOUR_LEVELS_THE_FALLBACK_SEARCHES/cwd"
mkdir -p "$UNRELATED"

mkrepo() {
  mkdir -p "$1"
  git -C "$1" init -q -b main >/dev/null 2>&1
  set_fixture_identity "$1"
  printf 'seed\n' >"$1/README"
  git -C "$1" add README
  git -C "$1" commit -q -m seed
}

top() { git -C "$1" rev-parse --show-toplevel; }

FLEET="$T/fleet"
ROOT="$T/root"
mkdir -p "$ROOT" "$T/home" "$T/bin"
mkrepo "$FLEET/github.com/o/a"
mkrepo "$FLEET/github.com/o/b"
mkrepo "$FLEET/github.com/o/c"
A="$(top "$FLEET/github.com/o/a")"
B="$(top "$FLEET/github.com/o/b")"
C="$(top "$FLEET/github.com/o/c")"
git -C "$A" worktree add -q -b wa "$ROOT/a-wt" >/dev/null 2>&1
git -C "$B" worktree add -q -b wb "$ROOT/b-wt" >/dev/null 2>&1
mkdir "$ROOT/broken" "$ROOT/plain"
printf 'gitdir: %s\n' "$T/nowhere/.git/worktrees/broken" >"$ROOT/broken/.git"

GLOBAL="$T/gitconfig"
git config --file "$GLOBAL" worktreeroot.path "$ROOT"

GHQ="$T/bin/ghq"
printf '#!/usr/bin/env bash\n[[ "$*" == "root --all" ]] && printf "%%s\\n" "%s"\n' "$FLEET" >"$GHQ"
chmod +x "$GHQ"

RC=0
OUT=""
ERR=""
run_disc() {
  local global="$1" ghq="$2"
  shift 2
  OUT="$(cd "$UNRELATED" && HOME="$T/home" GIT_CONFIG_GLOBAL="$global" REPO_FLEET_GHQ_BIN="$ghq" \
    CLAUDE_PROJECT_DIR="${PROJ_ENV:-}" bash "$DISCOVER" "$@" 2>"$T/err")"
  RC=$?
  ERR="$(cat "$T/err")"
}

rows() { printf '%s\n' "$OUT" | awk -F'\t' -v k="$1" -v p="$2" '$1 == k && $2 == p'; }

run_disc "$GLOBAL" "$T/bin/no-ghq" --repo-dir "$A"
assert_exit "named repository: exits 0" 0 "$RC"
assert_eq "root from worktreeroot.path" $'root\t'"$ROOT"$'\tgit-config' "$(rows root "$ROOT")"
assert_eq "named repository and its one linked worktree" $'repo\t'"$A"$'\t1' "$(rows repo "$A")"
assert_eq "a repository owning a worktree under the root is listed though not named" \
  $'repo\t'"$B"$'\t1' "$(rows repo "$B")"
assert_eq "worktree mapped to its owning repository" $'worktree\t'"$ROOT/a-wt"$'\t'"$A" \
  "$(rows worktree "$ROOT/a-wt")"
assert_eq "another repository's worktree mapped to it" $'worktree\t'"$ROOT/b-wt"$'\t'"$B" \
  "$(rows worktree "$ROOT/b-wt")"
assert_eq "a .git pointer git cannot resolve has no owner" $'worktree\t'"$ROOT/broken"$'\t-' \
  "$(rows worktree "$ROOT/broken")"
assert_eq "a directory with no .git is left to the root scan" "" "$(rows worktree "$ROOT/plain")"
assert_eq "an undiscovered repository with no worktree is absent" "" "$(rows repo "$C")"

run_disc "$GLOBAL" "$T/bin/no-ghq" --repo-dir "$ROOT/a-wt" --repo-dir "$A"
assert_eq "a linked worktree named as a repository maps to its main checkout, once" \
  $'repo\t'"$A"$'\t1' "$(rows repo "$A")"
assert_eq "no repository row for the linked worktree itself" "" "$(rows repo "$ROOT/a-wt")"

run_disc "$GLOBAL" "$GHQ"
assert_exit "ghq discovery: exits 0" 0 "$RC"
assert_eq "ghq discovery finds a repository with no worktrees" $'repo\t'"$C"$'\t0' "$(rows repo "$C")"
assert_eq "ghq discovery finds a repository with a worktree" $'repo\t'"$A"$'\t1' "$(rows repo "$A")"

ROOT2="$T/root2"
mkdir -p "$ROOT2"
git -C "$C" config worktreeroot.path "$ROOT2"
run_disc "$GLOBAL" "$GHQ"
assert_eq "a per-repository worktreeroot.path adds its root" $'root\t'"$ROOT2"$'\tgit-config' \
  "$(rows root "$ROOT2")"
assert_eq "the machine-level root is still listed" $'root\t'"$ROOT"$'\tgit-config' "$(rows root "$ROOT")"
git -C "$C" config --unset worktreeroot.path

mkdir -p "$T/home/.claude"
git config --file "$T/home/.claude/repo-fleet-hygiene.conf" fleet.repo "$C"
run_disc "$GLOBAL" "$T/bin/no-ghq"
assert_eq "user-global fleet config names a repository" $'repo\t'"$C"$'\t0' "$(rows repo "$C")"
run_disc "$GLOBAL" "$T/bin/no-ghq" --repo-dir "$A"
assert_eq "named repositories replace the configured scope" "" "$(rows repo "$C")"

mkrepo "$FLEET/github.com/o/e"
E="$(top "$FLEET/github.com/o/e")"
mkdir -p "$T/proj/.claude"
git config --file "$T/proj/.claude/repo-fleet-hygiene.conf" fleet.repo "$E"
run_disc "$GLOBAL" "$T/bin/no-ghq" --project-dir "$T/proj"
assert_eq "project fleet config names a repository" $'repo\t'"$E"$'\t0' "$(rows repo "$E")"
assert_eq "project fleet config shadows the user-global one" "" "$(rows repo "$C")"
# shellcheck disable=SC2016
run_disc "$GLOBAL" "$T/bin/no-ghq" --project-dir '${CLAUDE_PROJECT_DIR}'
assert_eq "an unexpanded project directory falls to the user-global config" \
  $'repo\t'"$C"$'\t0' "$(rows repo "$C")"
PROJ_ENV="$T/proj"
run_disc "$GLOBAL" "$T/bin/no-ghq"
assert_eq "without the flag, CLAUDE_PROJECT_DIR from the environment is read" \
  $'repo\t'"$E"$'\t0' "$(rows repo "$E")"
run_disc "$GLOBAL" "$T/bin/no-ghq" --project-dir "$T/no-such-project"
assert_eq "the flag outranks the environment" $'repo\t'"$C"$'\t0' "$(rows repo "$C")"
PROJ_ENV=""
run_disc "$GLOBAL" "$T/bin/no-ghq" --project-dir
assert_exit "--project-dir without a value is a usage error" 2 "$RC"
rm -f "$T/home/.claude/repo-fleet-hygiene.conf"

mkrepo "$FLEET/github.com/o/d"
D="$(top "$FLEET/github.com/o/d")"
ROOT3="$T/root3"
mkdir -p "$ROOT3"
git -C "$D" worktree add -q -b wd "$ROOT/d-wt" >/dev/null 2>&1
git -C "$D" worktree add -q -b wd3 "$ROOT3/d-wt3" >/dev/null 2>&1
git -C "$D" config worktreeroot.path "$ROOT3"
run_disc "$GLOBAL" "$T/bin/no-ghq" --repo-dir "$A"
assert_eq "an owner found by the scan contributes its root" $'root\t'"$ROOT3"$'\tgit-config' \
  "$(rows root "$ROOT3")"
assert_eq "that root is scanned" $'worktree\t'"$ROOT3/d-wt3"$'\t'"$D" "$(rows worktree "$ROOT3/d-wt3")"
git -C "$D" worktree remove --force "$ROOT/d-wt" >/dev/null 2>&1

git -C "$A" worktree add -q -b wnest "$ROOT/a-wt/.work/nested" >/dev/null 2>&1
mkdir -p "$ROOT/group"
git -C "$B" worktree add -q -b wdeep "$ROOT/group/b-deep" >/dev/null 2>&1
run_disc "$GLOBAL" "$T/bin/no-ghq" --repo-dir "$A"
assert_exit "nested worktrees: exits 0" 0 "$RC"
assert_eq "a worktree nested in another worktree is listed with its repository" \
  $'worktree\t'"$ROOT/a-wt/.work/nested"$'\t'"$A" "$(rows worktree "$ROOT/a-wt/.work/nested")"
assert_eq "a worktree under a plain directory below the root is listed" \
  $'worktree\t'"$ROOT/group/b-deep"$'\t'"$B" "$(rows worktree "$ROOT/group/b-deep")"
assert_eq "a direct child the scan found is not listed twice" \
  $'worktree\t'"$ROOT/a-wt"$'\t'"$A" "$(rows worktree "$ROOT/a-wt")"
assert_eq "the plain directory itself is no worktree row" "" "$(rows worktree "$ROOT/group")"
assert_eq "the nested worktree counts toward its repository" $'repo\t'"$A"$'\t2' "$(rows repo "$A")"
git -C "$A" worktree remove --force "$ROOT/a-wt/.work/nested" >/dev/null 2>&1
git -C "$B" worktree remove --force "$ROOT/group/b-deep" >/dev/null 2>&1
rmdir "$ROOT/group" "$ROOT/a-wt/.work"

TABBED="$ROOT/tab"$'\t'"wt"
if git -C "$A" worktree add -q -b wtab "$TABBED" >/dev/null 2>&1; then
  run_disc "$GLOBAL" "$T/bin/no-ghq" --repo-dir "$A"
  assert_eq "every row keeps three fields" "" \
    "$(printf '%s\n' "$OUT" | awk -F'\t' 'NF != 3')"
  assert_contains "the skipped path is named on stderr" "$ERR" "tab or newline"
  git -C "$A" worktree remove --force "$TABBED" >/dev/null 2>&1
else
  skip_case "a directory name holding a tab is not creatable on this host"
fi

printf '%s' "$T/opt-root" >"$T/fallback"
# shellcheck disable=SC2016
printf '%s' '${user_config.worktree_root}' >"$T/fallback-unset"
printf '%s' "$T/data" >"$T/data-root"
run_disc /dev/null "$T/bin/no-ghq" --repo-dir "$B" --fallback-root-file "$T/fallback" \
  --data-root-file "$T/data-root"
assert_eq "plugin option when no git key is set" $'root\t'"$T/opt-root"$'\tplugin-option' "$(rows root "$T/opt-root")"
run_disc /dev/null "$T/bin/no-ghq" --repo-dir "$B" --fallback-root-file "$T/fallback-unset" \
  --data-root-file "$T/data-root"
assert_eq "an unexpanded plugin option falls to the data directory" \
  $'root\t'"$T/data/worktrees"$'\tplugin-data' "$(rows root "$T/data/worktrees")"

run_disc /dev/null "$T/bin/no-ghq" --repo-dir "$B"
assert_exit "no rung resolves: exits 3" 3 "$RC"
assert_contains "no rung resolves: says so" "$ERR" "no worktree root resolved"
assert_eq "no rung resolves: repositories are still listed" $'repo\t'"$B"$'\t1' "$(rows repo "$B")"

git -C "$A" config melodic.worktreeroot "$ROOT"
run_disc /dev/null "$T/bin/no-ghq" --repo-dir "$A"
assert_eq "retired alias still answers" $'root\t'"$ROOT"$'\tgit-config' "$(rows root "$ROOT")"
assert_eq "retired alias left in place" "$ROOT" "$(git -C "$A" config --get melodic.worktreeroot)"
assert_eq "current key not written" "" "$(git -C "$A" config --local --get worktreeroot.path)"

run_disc /dev/null "$T/bin/no-ghq" --bogus
assert_exit "unknown argument is a usage error" 2 "$RC"
run_disc /dev/null "$T/bin/no-ghq" --repo-dir
assert_exit "--repo-dir without a value is a usage error" 2 "$RC"
run_disc /dev/null "$T/bin/no-ghq" --data-root-file "$T/missing"
assert_exit "a missing root file is a usage error" 2 "$RC"

OLD_GIT_BIN="$T/old-git-bin"
mkdir -p "$OLD_GIT_BIN"
{
  printf '#!/usr/bin/env bash\n'
  # shellcheck disable=SC2016  # the $@ belongs to the generated stub, not here.
  printf 'case " $* " in *" worktree list "*" -z "*) echo "error: unknown switch z" >&2; exit 129 ;; esac\n'
  # shellcheck disable=SC2016
  printf 'if [[ "${1:-}" == --version ]]; then echo "git version 2.35.0"; exit 0; fi\n'
  printf 'exec %q "$@"\n' "$(command -v git)"
} >"$OLD_GIT_BIN/git"
chmod +x "$OLD_GIT_BIN/git"
PATH_SAVED="$PATH"
PATH="$OLD_GIT_BIN:$PATH_SAVED"
run_disc "$GLOBAL" "$T/bin/no-ghq" --repo-dir "$A"
PATH="$PATH_SAVED"
assert_exit "git without worktree list -z fails closed (exit 5)" 5 "$RC"
assert_contains "the old-git failure names the floor" "$ERR" "git >= 2.36.0"
assert_contains "the old-git failure names the installed version" "$ERR" "git version 2.35.0"
assert_eq "the old-git failure prints no inventory" "" "$OUT"

mkinputs() {
  mkdir -p "$1"
  # shellcheck disable=SC2016 # the literal unexpanded token is the point
  printf '%s' '${user_config.worktree_root}' >"$1/worktree-root"
  printf '%s' "$2" >"$1/data-root"
}
dir_state() { [[ -e "$1" ]] && echo present || echo absent; }

inputs="$T/inputs-ok"
mkinputs "$inputs" "$T/data"
run_disc /dev/null "$T/bin/no-ghq" --repo-dir "$B" --fallback-root-file "$inputs/worktree-root" \
  --data-root-file "$inputs/data-root" --remove-input-files
assert_exit "--remove-input-files: exits 0" 0 "$RC"
assert_eq "--remove-input-files: the files were read first" \
  $'root\t'"$T/data/worktrees"$'\tplugin-data' "$(rows root "$T/data/worktrees")"
assert_eq "--remove-input-files: input dir removed after success" absent "$(dir_state "$inputs")"

inputs="$T/inputs-no-root"
# shellcheck disable=SC2016 # the literal unexpanded token is the point
mkinputs "$inputs" '${CLAUDE_PLUGIN_DATA}'
run_disc /dev/null "$T/bin/no-ghq" --repo-dir "$B" --fallback-root-file "$inputs/worktree-root" \
  --data-root-file "$inputs/data-root" --remove-input-files
assert_exit "--remove-input-files: no root still exits 3" 3 "$RC"
assert_eq "--remove-input-files: input dir removed after a non-zero exit" absent "$(dir_state "$inputs")"

inputs="$T/inputs-usage"
mkinputs "$inputs" "$T/data"
run_disc /dev/null "$T/bin/no-ghq" --fallback-root-file "$inputs/worktree-root" \
  --data-root-file "$inputs/data-root" --remove-input-files --bogus
assert_exit "--remove-input-files: unknown flag still exits 2" 2 "$RC"
assert_eq "--remove-input-files: input dir removed after a later usage error" absent "$(dir_state "$inputs")"

inputs="$T/inputs-newline"
mkinputs "$inputs" "$T/data"$'\n'
run_disc /dev/null "$T/bin/no-ghq" --data-root-file "$inputs/data-root" \
  --fallback-root-file "$inputs/worktree-root" --remove-input-files
assert_exit "--remove-input-files: a root file holding a newline still exits 2" 2 "$RC"
assert_eq "--remove-input-files: input dir removed after an unreadable file" absent "$(dir_state "$inputs")"

inputs="$T/inputs-shared"
mkinputs "$inputs" "$T/data"
printf 'x\n' >"$inputs/unrelated"
run_disc /dev/null "$T/bin/no-ghq" --repo-dir "$B" --fallback-root-file "$inputs/worktree-root" \
  --data-root-file "$inputs/data-root" --remove-input-files
assert_file_absent "--remove-input-files: handed file removed from a shared dir" "$inputs/data-root"
assert_file_absent "--remove-input-files: the other handed file removed too" "$inputs/worktree-root"
assert_file_exists "--remove-input-files: an unrelated file is kept" "$inputs/unrelated"

inputs="$T/inputs-kept"
mkinputs "$inputs" "$T/data"
run_disc /dev/null "$T/bin/no-ghq" --repo-dir "$B" --fallback-root-file "$inputs/worktree-root" \
  --data-root-file "$inputs/data-root"
assert_file_exists "without --remove-input-files the input files stay" "$inputs/data-root"

run_zsh_block() {
  # shellcheck disable=SC2016 # zsh expands the positional parameters
  (cd "$UNRELATED" && HOME="$T/home" GIT_CONFIG_GLOBAL=/dev/null REPO_FLEET_GHQ_BIN="$T/bin/no-ghq" \
    zsh -fc 'bash "$1" --repo-dir "$2" --fallback-root-file "$3/worktree-root" \
      --data-root-file "$3/data-root" --project-dir "$4" --remove-input-files' \
    zsh "$DISCOVER" "$B" "$1" "$T/no-such-project" >/dev/null 2>&1)
}
if command -v zsh >/dev/null 2>&1; then
  inputs="$T/inputs-zsh-ok"
  mkinputs "$inputs" "$T/data"
  run_zsh_block "$inputs"
  assert_exit "zsh: the block exits with the helper's code on success" 0 "$?"
  assert_eq "zsh: no temp directory left after success" absent "$(dir_state "$inputs")"
  inputs="$T/inputs-zsh-no-root"
  # shellcheck disable=SC2016 # the literal unexpanded token is the point
  mkinputs "$inputs" '${CLAUDE_PLUGIN_DATA}'
  run_zsh_block "$inputs"
  assert_exit "zsh: the block exits with the helper's code on a refusal" 3 "$?"
  assert_eq "zsh: no temp directory left after a refusal" absent "$(dir_state "$inputs")"
else
  skip_case "zsh not available: the status block's zsh run is not exercised"
fi

RESOLVE="$SCRIPT_DIR/worktree-root-resolve.sh"
OUTSIDE_HOME="$T/inc-home"
CHEZMOI_REPO="$OUTSIDE_HOME/.local/share/chezmoi"
CHEZMOI_WT_ROOT="$OUTSIDE_HOME/.local/share/chezmoi-worktrees"
REL_WT_ROOT="$T/rel-wt-root"
mkdir -p "$OUTSIDE_HOME/.config/git" "$CHEZMOI_WT_ROOT" "$REL_WT_ROOT"
mkrepo "$CHEZMOI_REPO"
CHEZMOI_TOP="$(top "$CHEZMOI_REPO")"
git -C "$CHEZMOI_TOP" worktree add -q -b feat/chezmoi-wt "$CHEZMOI_WT_ROOT/chezmoi-wt1" >/dev/null 2>&1

printf '[worktreeroot]\n\tpath = ~/.local/share/chezmoi-worktrees\n' >"$OUTSIDE_HOME/.config/git/chezmoi.gitconfig"
printf '[worktreeroot]\n\tpath = %s\n' "$REL_WT_ROOT" >"$OUTSIDE_HOME/.config/git/rel.gitconfig"
INC_GLOBAL="$OUTSIDE_HOME/.config/git/config"
{
  printf '[worktreeroot]\n\tpath = %s\n' "$ROOT"
  printf '[includeIf "gitdir:~/.local/share/chezmoi/"]\n\tpath = ~/.config/git/chezmoi.gitconfig\n'
  printf '[includeIf "gitdir:/nonexistent-repo/"]\n\tpath = rel.gitconfig\n'
  printf '[includeIf "gitdir:/missing-file/"]\n\tpath = does-not-exist.gitconfig\n'
} >"$INC_GLOBAL"

ALL_ROOTS="$(cd "$UNRELATED" && HOME="$OUTSIDE_HOME" GIT_CONFIG_GLOBAL="$INC_GLOBAL" GIT_CONFIG_NOSYSTEM=1 \
  bash "$RESOLVE" --all)"
assert_exit "worktree-root-resolve --all exits 0" 0 "$?"
assert_contains "--all includes the global root" "$ALL_ROOTS" "$ROOT"
assert_contains "--all includes the tilde-expanded includeIf root" "$ALL_ROOTS" "$CHEZMOI_WT_ROOT"
assert_contains "--all includes the relative-path includeIf root" "$ALL_ROOTS" "$REL_WT_ROOT"

COND_GLOBAL="$OUTSIDE_HOME/.config/git/cond-config"
{
  printf '[worktreeroot]\n\tpath = %s\n' "$ROOT"
  printf '[includeIf "gitdir/i:~/.local/share/chezmoi/"]\n\tpath = ~/.config/git/chezmoi.gitconfig\n'
} >"$COND_GLOBAL"
EXPECTED_ROOTS="$ROOT"$'\n'"$CHEZMOI_WT_ROOT"
for cwd in "$UNRELATED" "$CHEZMOI_TOP" "$CHEZMOI_WT_ROOT/chezmoi-wt1"; do
  COND_ROOTS="$(cd "$cwd" && HOME="$OUTSIDE_HOME" GIT_CONFIG_GLOBAL="$COND_GLOBAL" GIT_CONFIG_NOSYSTEM=1 \
    bash "$RESOLVE" --all)"
  assert_eq "--all from $cwd lists the global root and the includeIf root once each" \
    "$EXPECTED_ROOTS" "$COND_ROOTS"
done
SHARE_WT_ROOT="$T/share-wt-root"
NESTED_GLOBAL="$OUTSIDE_HOME/.config/git/nested-config"
{
  printf '[worktreeroot]\n\tpath = %s\n' "$SHARE_WT_ROOT"
  printf '[includeIf "gitdir/i:~/.local/share/chezmoi/"]\n\tpath = ~/.config/git/chezmoi.gitconfig\n'
} >"$OUTSIDE_HOME/.config/git/share.gitconfig"
{
  printf '[worktreeroot]\n\tpath = %s\n' "$ROOT"
  printf '[includeIf "gitdir/i:~/.local/share/"]\n\tpath = ~/.config/git/share.gitconfig\n'
} >"$NESTED_GLOBAL"
NESTED_ROOTS="$(cd "$CHEZMOI_TOP" && HOME="$OUTSIDE_HOME" GIT_CONFIG_GLOBAL="$NESTED_GLOBAL" GIT_CONFIG_NOSYSTEM=1 \
  bash "$RESOLVE" --all)"
assert_eq "--all inside a repository both nested includeIfs match lists each file's own root" \
  "$ROOT"$'\n'"$SHARE_WT_ROOT"$'\n'"$CHEZMOI_WT_ROOT" "$NESTED_ROOTS"

COND_REPO_ROOT="$(cd "$CHEZMOI_TOP" && HOME="$OUTSIDE_HOME" GIT_CONFIG_GLOBAL="$COND_GLOBAL" GIT_CONFIG_NOSYSTEM=1 \
  bash "$RESOLVE")"
assert_eq "a repository the includeIf matches still resolves to the included root" \
  "$CHEZMOI_WT_ROOT" "$COND_REPO_ROOT"
COND_OTHER_ROOT="$(cd "$A" && HOME="$OUTSIDE_HOME" GIT_CONFIG_GLOBAL="$COND_GLOBAL" GIT_CONFIG_NOSYSTEM=1 \
  bash "$RESOLVE")"
assert_eq "a repository the includeIf does not match resolves to the global root" "$ROOT" "$COND_OTHER_ROOT"

bash "$RESOLVE" --all --repo-dir "$A" >/dev/null 2>&1
assert_exit "--all combined with --repo-dir is usage (exit 2)" 2 "$?"

OUT="$(cd "$UNRELATED" && HOME="$OUTSIDE_HOME" GIT_CONFIG_GLOBAL="$INC_GLOBAL" GIT_CONFIG_NOSYSTEM=1 \
  REPO_FLEET_GHQ_BIN="$T/bin/no-ghq" bash "$DISCOVER" 2>"$T/err")"
RC=$?
assert_exit "discover with includeIf root outside ghq exits 0" 0 "$RC"
assert_eq "discover emits the conditional includeIf root" \
  $'root\t'"$CHEZMOI_WT_ROOT"$'\tgit-config' "$(rows root "$CHEZMOI_WT_ROOT")"
assert_eq "discover finds the worktree under the conditional root" \
  $'worktree\t'"$CHEZMOI_WT_ROOT/chezmoi-wt1"$'\t'"$CHEZMOI_TOP" "$(rows worktree "$CHEZMOI_WT_ROOT/chezmoi-wt1")"
assert_eq "discover registers the outside-ghq owning repo" \
  $'repo\t'"$CHEZMOI_TOP"$'\t1' "$(rows repo "$CHEZMOI_TOP")"

[[ $FAILED -eq 0 ]] || exit 1
