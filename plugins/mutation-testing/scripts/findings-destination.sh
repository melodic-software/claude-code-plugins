#!/usr/bin/env bash
# Exit 0 = the findings file may be written; its path is printed.
# Exit 1 = refused: nothing may be written, for the printed reason.
# Exit 2 = usage error.

set -uo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Prove that git ignores a findings file, and prepare its directory, before anything writes it.

Usage:
  bash findings-destination.sh <memory-root> <findings-file>
  bash findings-destination.sh --help

  <memory-root>    the memory root, absolute or relative to the current directory
  <findings-file>  the file to write, below the memory root

Prints one of:
  ok <path>                          write the findings to this path
  refused: tracked space: <why>      git would pick the file up, or the root holds tracked files
  refused: not evaluated: <why>      the proof could not be made; the destination is unknown
  refused: invalid root: <why>       the root is empty, a repository root or inside a .git directory
A `guard: <path>` line means the root had no .gitignore and one holding `*` was written.
An existing findings file is never reused: <path> then ends in -2, -3 and so on.
EOF
}

die() {
  printf 'findings-destination: %s\n' "$1" >&2
  exit 2
}
refuse() {
  printf 'refused: %s\n' "$1"
  exit 1
}

[[ "${1:-}" != -h && "${1:-}" != --help ]] || {
  usage
  exit 0
}
[[ "${1:-}" != -- ]] || shift
[[ $# -eq 2 ]] || die "need <memory-root> <findings-file>; see --help"
[[ "$1$2" != *[[:cntrl:]]* ]] || die "a path holds a control character"

resolve_nearest_existing() {
  local d="${1//\\//}" tail="" base
  [[ "$d" == /* || "$d" =~ ^[A-Za-z]:/ ]] || d="$PWD/$d"
  while [[ ! -d "$d" ]]; do
    [[ ! -e "$d" && ! -L "$d" ]] || return 1
    d="${d%/}"
    base="${d##*/}"
    [[ "$base" != .. ]] || return 1
    [[ "$base" == . || -z "$base" ]] || tail="/$base$tail"
    d="${d%/*}"
    [[ -n "$d" ]] || d=/
  done
  ANCESTOR="$(CDPATH='' cd -P -- "$d" 2>/dev/null && pwd -P)" || return 1
  PHYS="${ANCESTOR%/}$tail"
  [[ -n "$PHYS" ]] || PHYS=/
}

[[ -n "${1//[[:space:]]/}" ]] || refuse "invalid root: the memory root is empty"
resolve_nearest_existing "$1" || refuse "not evaluated: the memory root does not resolve to a directory: $1"
root="$PHYS"
name="${2##*[/\\]}"
[[ -n "$name" && "$name" != . && "$name" != .. ]] || die "the findings file has no file name: $2"
dir="${2%"$name"}"
resolve_nearest_existing "${dir:-.}" || refuse "not evaluated: the findings directory does not resolve: $2"
dir="$PHYS"
near="$ANCESTOR"
[[ "$dir" == "$root" || "$dir" == "$root"/* ]] || refuse "not evaluated: $dir is not below the memory root $root"
[[ "$dir/" != */.git/* ]] || refuse "invalid root: $dir is inside a .git directory"

walked="$dir"
while [[ ! -e "$walked/.git" ]]; do
  [[ -n "$walked" ]] || break
  walked="${walked%/*}"
done
[[ -e "$walked/.git" ]] || walked=""
reported="$(git -C "$near" rev-parse --show-toplevel 2>/dev/null)" || reported=""
[[ -n "$walked$reported" ]] ||
  refuse "not evaluated: no checkout could be shown to govern $root"

without_git_env() {
  env -u GIT_DIR -u GIT_WORK_TREE -u GIT_COMMON_DIR -u GIT_INDEX_FILE -u GIT_CEILING_DIRECTORIES \
    git -C "$walked" "$@"
}
ambient() { git -C "$reported" "$@"; }
probes=()
[[ -z "$walked" ]] || probes+=(without_git_env)
[[ -z "$reported" ]] || probes+=(ambient)

for top in "$walked" "$reported"; do
  [[ -n "$top" ]] || continue
  [[ ! "$root" -ef "$top" && "$root" != "$top" ]] ||
    refuse "invalid root: $root is the root of a checkout"
done

for probe in "${probes[@]}"; do
  tracked="$("$probe" --literal-pathspecs ls-files -- "$root" 2>/dev/null)" ||
    refuse "not evaluated: git ls-files failed for $root"
  [[ -z "$tracked" ]] || refuse "tracked space: $root holds tracked files"
done
if [[ -d "$root" ]]; then
  shopt -s nullglob dotglob
  for entry in "$root"/*; do
    case "${entry##*/}" in
      .gitignore | *.md | desktop.ini | Thumbs.db | .DS_Store) continue ;;
      *) [[ -d "$entry" ]] || refuse "tracked space: $root looks like source, it holds ${entry##*/}" ;;
    esac
  done
fi

mkdir -p -- "$root" || refuse "not evaluated: cannot create $root"
if [[ ! -e "$root/.gitignore" && ! -L "$root/.gitignore" ]]; then
  printf '*\n' >"$root/.gitignore" || refuse "not evaluated: cannot write $root/.gitignore"
  printf 'guard: %s\n' "$root/.gitignore"
fi
mkdir -p -- "$dir" || refuse "not evaluated: cannot create $dir"

file="$dir/$name"
stem="$file" ext=""
[[ "$name" != ?*.* ]] || { stem="${file%.*}" ext=".${file##*.}"; }
n=2
while [[ -e "$file" || -L "$file" ]]; do
  file="$stem-$n$ext"
  n=$((n + 1))
done
for probe in "${probes[@]}"; do
  "$probe" check-ignore -q -- "$file" 2>/dev/null
  case $? in
    0) ;;
    1) refuse "tracked space: git does not ignore $file" ;;
    *) refuse "not evaluated: git check-ignore failed for $file" ;;
  esac
done
printf 'ok %s\n' "$file"
