#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/findings-destination.sh"
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE GIT_CEILING_DIRECTORIES GIT_COMMON_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null

WORK="$(mktemp -d)" || exit 2
WORK="$(cd -P "$WORK" && pwd -P)" || exit 2
trap 'rm -rf "$WORK"' EXIT

fails=0
check() {
  local want="$1" text="$2" label="$3" out rc
  shift 3
  out="$(bash "$SUT" "$@" 2>&1)"
  rc=$?
  if [[ "$rc" -eq "$want" && "$out" == *"$text"* ]]; then
    printf 'ok   - %s\n' "$label"
  else
    printf 'FAIL - %s: exit %s, output: %s\n' "$label" "$rc" "$out" >&2
    fails=$((fails + 1))
  fi
}
absent() {
  if [[ ! -e "$1" ]]; then
    printf 'ok   - %s\n' "$2"
  else
    printf 'FAIL - %s: %s exists\n' "$2" "$1" >&2
    fails=$((fails + 1))
  fi
}
repo() {
  git init -q "$1"
  git -C "$1" config user.email t@example.invalid
  git -C "$1" config user.name t
  mkdir -p "$1/src"
  printf 'x\n' >"$1/src/a.py"
  git -C "$1" add -A
  git -C "$1" commit -q -m base
}
F=reviews/b/run.md

repo "$WORK/r"
cd "$WORK/r" || exit 1
check 0 "guard: $WORK/r/.work/.gitignore" "a fresh root gets the guard" .work ".work/$F"
check 0 "ok $WORK/r/.work/$F" "a guarded root is accepted" .work ".work/$F"
[[ -z "$(git status --porcelain)" ]] || {
  echo "FAIL - git status is not clean" >&2
  fails=$((fails + 1))
}
printf 'x\n' >".work/$F"
check 0 "ok $WORK/r/.work/reviews/b/run-2.md" "an existing file is never reused" .work ".work/$F"
printf 'x\n' >.work/reviews/b/run-2.md
check 0 "run-3.md" "the smallest free number is taken" "$WORK/r/.work" "$WORK/r/.work/$F"

check 1 "invalid root" "an empty root" "" "$F"
check 1 "invalid root" "the repository root" . "$F"
check 1 "invalid root" "the repository root through .." src/.. "$F"
check 1 "invalid root" "inside .git" .git/x ".git/x/$F"
check 1 "not evaluated" "a file outside the root" .work "elsewhere/$F"
check 1 "holds tracked files" "a tracked source directory" src "src/$F"
absent src/.gitignore "the guard is not written into source"
mkdir new && printf 'x\n' >new/b.py
check 1 "looks like source" "an untracked source directory" new "new/$F"
absent new/.gitignore "the guard is not written into untracked source"
git rm -rq --cached src && rm -rf src
git reset -q
check 1 "holds tracked files" "tracked files deleted from disk" src "src/$F"

mkdir narrow && printf 'other\n' >narrow/.gitignore
check 1 "git does not ignore" "a narrower .gitignore" narrow "narrow/$F"
mkdir neg && printf '*\n!reviews/\n!reviews/**\n' >neg/.gitignore
check 1 "git does not ignore" "a negated ignore rule" neg "neg/$F"

git worktree add -q "$WORK/wt" -b wt
check 0 "ok $WORK/wt/.work/$F" "a linked worktree" "$WORK/wt/.work" "$WORK/wt/.work/$F"
mkdir "$WORK/out"
check 1 "no checkout could be shown" "outside every checkout" "$WORK/out/m" "$WORK/out/m/$F"
absent "$WORK/out/m" "nothing is created outside every checkout"
ln -s "$WORK/wt" "$WORK/out/link"
check 1 "invalid root" "a symlink to a checkout root" "$WORK/out/link" "$WORK/out/link/$F"
check 0 "ok $WORK/wt/mem/$F" "a symlinked parent resolves into its checkout" "$WORK/out/link/mem" "$WORK/out/link/mem/$F"
ln -s "$WORK/nowhere" "$WORK/r/dangling"
check 1 "not evaluated" "a dangling symlink" dangling "dangling/$F"

git init -q --bare "$WORK/bare.git"
check 1 "refused" "a bare repository" "$WORK/bare.git/m" "$WORK/bare.git/m/$F"
absent "$WORK/bare.git/m" "nothing is created in a bare repository"
mkdir "$WORK/tree"
git --git-dir="$WORK/bare.git" config core.bare false
git --git-dir="$WORK/bare.git" config core.worktree "$WORK/tree"
check 1 "no checkout could be shown" "a core.worktree layout" "$WORK/tree/m" "$WORK/tree/m/$F"
absent "$WORK/tree/m" "nothing is created in a core.worktree layout"

printf 'x\n' >"$WORK/tree/t.py"
GIT_DIR="$WORK/bare.git" GIT_WORK_TREE="$WORK/tree" git add t.py
GIT_DIR="$WORK/bare.git" GIT_WORK_TREE="$WORK/tree" check 0 "ok $WORK/tree/m/$F" "GIT_DIR and GIT_WORK_TREE name the checkout" "$WORK/tree/m" "$WORK/tree/m/$F"
GIT_DIR="$WORK/bare.git" GIT_WORK_TREE="$WORK/tree" check 1 "refused" "a checkout on disk under another GIT_DIR" src "src/$F"
GIT_CEILING_DIRECTORIES="$WORK/r" check 0 "ok" "a discovery limit does not hide the checkout" "$WORK/r/deep/m" "$WORK/r/deep/m/$F"
check 2 "need <memory-root>" "one argument" .work

((fails == 0)) || exit 1
echo "all passed"
