#!/usr/bin/env bash

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RESOLVER="${SCRIPT_DIR}/resolve-remote.sh"

if [[ ! -x "$RESOLVER" ]]; then
  echo "FAIL: resolver missing or not executable: $RESOLVER" >&2
  exit 1
fi

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

WORKDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORKDIR"' EXIT

make_repo() {
  local name="$1"
  shift
  local repo="$WORKDIR/$name"
  mkdir -p "$repo"
  git -C "$repo" init -q -b main
  git -C "$repo" config user.email "test@example.com"
  git -C "$repo" config user.name "Test"
  git -C "$repo" commit -q --allow-empty -m "init"
  for pair in "$@"; do
    git -C "$repo" remote add "${pair%%=*}" "${pair#*=}"
  done
  echo "$repo"
}

resolve_case() {
  local desc="$1" cwd="$2" want="out='$3' exit=$4" out
  shift 4
  out=$(cd "$cwd" && bash "$RESOLVER" "$@" 2>/dev/null)
  assert_eq "$desc" "$want" "out='$out' exit=$?"
}

run_test() {
  resolve_case "$1" "$2" "$4" "$5" "${@:6}" "$3"
}

run_push_test() {
  run_test "$1" "$2" "$3" "$4" "$5" --push
}

repo=$(make_repo "origin-only" origin=/dev/null)
run_test "sole origin remote resolves to origin" "$repo" "main" "origin" 0

repo=$(make_repo "origin-plus-fork" origin=/dev/null fork=/dev/null)
run_test "origin wins over other remotes when unconfigured" "$repo" "main" "origin" 0

repo=$(make_repo "explicit-branch-remote" origin=/dev/null fork=/dev/null)
git -C "$repo" config branch.main.remote fork
run_test "branch.<name>.remote overrides origin" "$repo" "main" "fork" 0

repo=$(make_repo "dot-remote" origin=/dev/null)
git -C "$repo" config branch.main.remote .
run_test "branch.<name>.remote=. falls through to origin" "$repo" "main" "origin" 0

repo=$(make_repo "vendor-clone" vendor=/dev/null)
run_test "sole non-origin remote resolves (vendor clone)" "$repo" "main" "vendor" 0

repo=$(make_repo "fork-upstream-no-origin" fork=/dev/null upstream=/dev/null)
run_test "multiple non-origin remotes with no origin fails loudly" "$repo" "main" "" 1

repo=$(make_repo "no-remotes")
run_test "no remotes configured fails loudly" "$repo" "main" "" 1

repo=$(make_repo "tri-pushremote" origin=/dev/null upstream=/dev/null)
git -C "$repo" config branch.main.remote upstream
git -C "$repo" config branch.main.pushRemote origin
run_test "fetch path still resolves branch.<name>.remote (upstream)" "$repo" "main" "upstream" 0
run_push_test "push honors branch.<name>.pushRemote over branch.<name>.remote" "$repo" "main" "origin" 0

repo=$(make_repo "tri-pushdefault" origin=/dev/null upstream=/dev/null)
git -C "$repo" config branch.main.remote upstream
git -C "$repo" config remote.pushDefault origin
run_push_test "push honors remote.pushDefault over branch.<name>.remote" "$repo" "main" "origin" 0

repo=$(make_repo "tri-both" origin=/dev/null upstream=/dev/null fork=/dev/null)
git -C "$repo" config branch.main.remote upstream
git -C "$repo" config remote.pushDefault fork
git -C "$repo" config branch.main.pushRemote origin
run_push_test "branch.<name>.pushRemote wins over remote.pushDefault" "$repo" "main" "origin" 0

repo=$(make_repo "push-no-override" origin=/dev/null upstream=/dev/null)
git -C "$repo" config branch.main.remote upstream
run_push_test "push falls through to branch.<name>.remote when unset" "$repo" "main" "upstream" 0

repo=$(make_repo "push-dot" origin=/dev/null upstream=/dev/null)
git -C "$repo" config branch.main.remote upstream
git -C "$repo" config branch.main.pushRemote .
git -C "$repo" config remote.pushDefault .
run_push_test "push pushRemote/pushDefault=. falls through to branch.<name>.remote" "$repo" "main" "upstream" 0

repo=$(make_repo "push-only-default" origin=/dev/null fork=/dev/null)
git -C "$repo" config remote.pushDefault fork
run_push_test "push resolves remote.pushDefault with no branch.<name>.remote" "$repo" "main" "fork" 0

repo=$(make_repo "push-ambiguous" fork=/dev/null upstream=/dev/null)
run_push_test "push mode fails loudly on ambiguous fallback" "$repo" "main" "" 1

OUTSIDE="$WORKDIR/outside"
mkdir -p "$OUTSIDE"
export GIT_CEILING_DIRECTORIES="$WORKDIR"
run_dir_test() { resolve_case "$1" "$OUTSIDE" "${@:2}"; }

repo=$(make_repo "dir-tri" origin=/dev/null upstream=/dev/null)
git -C "$repo" config branch.main.remote upstream
git -C "$repo" config branch.main.pushRemote origin
run_dir_test "--dir reads the checkout's current branch and fetch remote" "upstream" 0 --dir "$repo"
run_dir_test "--push --dir reads the checkout's push remote for a named branch" "origin" 0 --push --dir "$repo" main
run_dir_test "--dir before --push reads the same push remote" "origin" 0 --dir "$repo" --push main
run_dir_test "without --dir, a shell outside every checkout finds no remote" "" 1 --push main
run_dir_test "--dir without a value is a usage error" "" 1 --dir
run_dir_test "an empty --dir is a usage error" "" 1 --dir ''
run_dir_test "--dir naming no directory is a usage error" "" 1 --dir "$WORKDIR/missing" main
run_dir_test "--dir given twice is a usage error" "" 1 --dir "$repo" --dir "$repo" main

[[ $FAILED -eq 0 ]] || exit 1
