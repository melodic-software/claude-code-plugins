#!/usr/bin/env bash
# test-scope: plugins/attribution/evals/*
set -euo pipefail
shopt -s inherit_errexit
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
evals="$(cd "$here/../evals" && pwd -P)"
rc=0
count=0

ok() { printf 'ok: %s\n' "$1"; }
fail() {
  printf 'FAIL: %s\n' "$1" >&2
  sed 's/^/  | /' "$said" >&2
  rc=1
}

scratch="$(mktemp -d)" || exit 2
trap 'rm -rf "$scratch"' EXIT
scratch="$(cd "$scratch" && pwd -P)"
said="$scratch/said"
: >"$said"

git init -q "$scratch/repo"
mkdir -p "$scratch/repo/inner"
git -C "$scratch/repo" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m base
base_head="$(git -C "$scratch/repo" rev-parse HEAD)"

launch() {
  launched=0
  (cd "$1" && env HOME="$scratch/home" TMPDIR="$scratch/tmp" "${@:3}" bash "$2") >"$said" 2>&1 || launched=$?
}
listing() { find "$1" -mindepth 1 -not -path "$1/.git/*" | LC_ALL=C sort; }

refuses() {
  local scaffold="$1" name="$2" dir="$3" label="$4" before after
  before="$(listing "$dir")"
  launch "$dir" "$scaffold"
  after="$(listing "$dir")"
  if [[ "$launched" != 3 ]]; then
    fail "$name: $label exits $launched, expected 3"
  elif [[ "$before" != "$after" ]]; then
    fail "$name: $label wrote files before refusing"
  else
    ok "$name: refuses $label"
  fi
}

mkdir -p "$scratch/home" "$scratch/tmp"
for scaffold in "$evals"/*/scaffold.sh; do
  name="$(basename "$(dirname "$scaffold")")"
  count=$((count + 1))
  refuses "$scaffold" "$name" "$scratch/home" "the home directory"
  refuses "$scaffold" "$name" "$scratch/repo" "a repository root"
  refuses "$scaffold" "$name" "$scratch/repo/inner" "a directory inside a repository outside TMPDIR"
  work="$scratch/work-$name"
  mkdir -p "$work"
  launch "$work" "$scaffold" GIT_CEILING_DIRECTORIES="$scratch"
  if ((launched == 0)); then
    ok "$name: builds in an empty directory outside any repository"
  else
    fail "$name: does not build in an empty directory outside any repository"
  fi

  inherited="$scratch/inherited-$name"
  mkdir -p "$inherited"
  launch "$inherited" "$scaffold" GIT_CEILING_DIRECTORIES="$scratch" GIT_DIR="$scratch/repo/.git"
  if [[ "$(git -C "$scratch/repo" rev-parse HEAD)" != "$base_head" || -n "$(git -C "$scratch/repo" ls-files)" ]]; then
    fail "$name: an inherited GIT_DIR let the scaffold write into the caller's repository"
    git -C "$scratch/repo" reset -q --soft "$base_head" && git -C "$scratch/repo" rm -rq --cached . 2>/dev/null || true
  elif ! git --git-dir="$inherited/.git" rev-parse -q --verify HEAD >/dev/null 2>&1; then
    fail "$name: an inherited GIT_DIR stops the scaffold from committing to its own repository"
  else
    ok "$name: an inherited GIT_DIR does not reach the caller's repository"
  fi

  indexed="$scratch/indexed-$name"
  mkdir -p "$indexed"
  launch "$indexed" "$scaffold" GIT_CEILING_DIRECTORIES="$scratch" GIT_INDEX_FILE="$scratch/caller-index"
  if [[ -e "$scratch/caller-index" ]]; then
    fail "$name: an inherited GIT_INDEX_FILE let the scaffold write the caller's index"
    rm -f "$scratch/caller-index"
  elif ! git --git-dir="$indexed/.git" rev-parse -q --verify HEAD >/dev/null 2>&1; then
    fail "$name: an inherited GIT_INDEX_FILE stops the scaffold from committing to its own repository"
  else
    ok "$name: an inherited GIT_INDEX_FILE does not reach the caller's index"
  fi

  GIT_COMMON_DIR="$scratch/none" refuses "$scaffold" "$name" "$scratch/repo" "a repository root under an inherited GIT_COMMON_DIR"

  while IFS= read -r path; do
    taken="$scratch/taken-$name/$path"
    mkdir -p "$taken"
    : >"$taken/$path"
    GIT_CEILING_DIRECTORIES="$scratch/taken-$name" refuses "$scaffold" "$name" "$taken" "a directory that already holds $path"
  done < <(cd "$work" && find . -mindepth 1 -maxdepth 1 -not -name .git | sed 's|^\./||' | LC_ALL=C sort)
done

if ((count < 16)); then
  fail "found $count scaffolds, expected at least 16"
fi
exit "$rc"
