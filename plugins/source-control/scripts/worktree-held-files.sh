#!/usr/bin/env bash
set -uo pipefail

PROG=${0##*/}

usage() {
  cat >&2 <<EOF
Usage: $PROG <worktree> [--main-root DIR] [--regenerable NAME]... [--newest-ctime]
       $PROG --print-regenerable [--regenerable NAME]...
       $PROG --print-archive-excluded
       $PROG --print-build-output

Lists the worktree's held files, one path per line relative to the worktree:
untracked or ignored files whose status-change time (ctime) is at or after the
birth time of the worktree's admin directory (<common-dir>/worktrees/<name>),
outside regenerable folders, other than .claude/settings.local.json (local
permission grants), not recorded in carried.index, and not identical to the
main checkout's file at the same path. Removing the worktree would lose
only these files' contents.

ctime, not mtime: cp -p, rsync -a and tar keep a source's mtime, and none of
them can set ctime.

Regenerable folders, skipped at any depth: $(printf '%s ' "${DEFAULT_REGENERABLE[@]}")
--regenerable NAME adds a folder name (repeatable): letters, digits, '.', '_'
and '-' only, not '.' or '..'.
WORKTREE_ARCHIVED_REGENERABLE adds folder names too, separated by spaces: their
files hold no worktree, and the reap's recovery archive still takes them.
--print-regenerable prints every regenerable folder name, one per line, and exits.
--print-archive-excluded prints the dependency caches and build output, the only
folders left out of the reap's recovery archive, one per line, and exits.
--print-build-output prints the build-output names among them (${BUILD_OUTPUT[*]}),
one per line, and exits; the reap's recovery archive keeps these unless it would
pass its size cap.
--newest-ctime ends a non-empty list with '# newest-ctime <epoch>', the newest
held file's ctime.

Exit status:
  0  no held file
  1  one or more held files (listed on stdout)
  2  usage error, or the path is a main checkout
  3  unreadable: no birth time, a git or stat failure
EOF
  exit 2
}

BUILD_OUTPUT=(bin obj dist build out target coverage)
read -r -a ARCHIVED_REGENERABLE <<<"${WORKTREE_ARCHIVED_REGENERABLE:-}"
DEFAULT_REGENERABLE=(
  node_modules .venv venv __pycache__ .pytest_cache .mypy_cache .ruff_cache .tox .nox
  .cache .next .turbo .parcel-cache .nyc_output .gradle .terraform
  "${BUILD_OUTPUT[@]}"
)

die() {
  printf '%s: %s\n' "$PROG" "$1" >&2
  exit "${2:-3}"
}

folder_name_ok() { [[ "$1" =~ ^[A-Za-z0-9._-]+$ && "$1" != . && "$1" != .. ]]; }

wt="" main_root="" newest_flag=false print_regen=false
regenerable=("${DEFAULT_REGENERABLE[@]}")
for name in ${ARCHIVED_REGENERABLE[@]+"${ARCHIVED_REGENERABLE[@]}"}; do
  folder_name_ok "$name" || die "WORKTREE_ARCHIVED_REGENERABLE holds an invalid folder name: $name" 2
  regenerable+=("$name")
done
while [[ $# -gt 0 ]]; do
  case "$1" in
    --main-root)
      [[ $# -ge 2 ]] || usage
      main_root="$2"
      shift 2
      ;;
    --regenerable)
      [[ $# -ge 2 ]] || usage
      folder_name_ok "$2" || usage
      regenerable+=("$2")
      shift 2
      ;;
    --newest-ctime)
      newest_flag=true
      shift
      ;;
    --print-regenerable)
      print_regen=true
      shift
      ;;
    --print-archive-excluded)
      printf '%s\n' "${DEFAULT_REGENERABLE[@]}"
      exit 0
      ;;
    --print-build-output)
      printf '%s\n' "${BUILD_OUTPUT[@]}"
      exit 0
      ;;
    -h | --help) usage ;;
    -*) usage ;;
    *)
      [[ -z "$wt" ]] || usage
      wt="$1"
      shift
      ;;
  esac
done
if $print_regen; then
  printf '%s\n' "${regenerable[@]}"
  exit 0
fi
[[ -n "$wt" ]] || usage

top="$(git -C "$wt" rev-parse --show-toplevel 2>/dev/null)" || die "not a git worktree: $wt"
wt="$top"
gd="$(git -C "$wt" rev-parse --absolute-git-dir 2>/dev/null)" || die "cannot resolve the git dir of $wt"
common="$(git -C "$wt" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || die "cannot resolve the common dir of $wt"
[[ "$gd" != "$common" ]] || die "$wt is a main checkout, not a linked worktree" 2
if [[ -z "$main_root" ]]; then
  main_root="${common%/.git}"
fi

# portability-ok: GNU stat only; elsewhere birth reads as unreadable and the caller reviews
birth="$(stat -c %W -- "$gd" 2>/dev/null)" || birth=""
[[ "$birth" =~ ^[1-9][0-9]*$ ]] || die "no birth time for $gd"

list="$(mktemp)" || die "cannot create a temp file"
stats="$(mktemp)" || {
  rm -f "$list"
  die "cannot create a temp file"
}
trap 'rm -f "$list" "$stats"' EXIT

declare -A carried=()
if [[ -e "$gd/carried.index" ]]; then
  GIT_INDEX_FILE="$gd/carried.index" git -C "$wt" ls-files -z >"$list" 2>/dev/null ||
    die "unreadable carried.index for $wt"
  while IFS= read -r -d '' rel; do
    carried["$rel"]=1
  done <"$list"
fi

excl=()
for name in "${regenerable[@]}"; do excl+=(-x "$name"); done
git -C "$wt" ls-files -o -z "${excl[@]}" >"$list" 2>/dev/null || die "git ls-files failed in $wt"
[[ -s "$list" ]] || exit 0
# portability-ok: GNU stat only; a failure reads as unreadable and the caller reviews
(cd -- "$wt" && xargs -0 -r stat --printf '%Z\t%n\0' -- <"$list" >"$stats" 2>/dev/null) ||
  die "stat failed under $wt"

held=0 newest=0
while IFS= read -r -d '' line; do
  ct="${line%%$'\t'*}"
  rel="${line#*$'\t'}"
  [[ "$ct" =~ ^[0-9]+$ ]] || die "unreadable ctime for $rel"
  ((ct >= birth)) || continue
  [[ -z "${carried[$rel]+x}" && "$rel" != .claude/settings.local.json ]] || continue
  if [[ -f "$main_root/$rel" && ! -L "$wt/$rel" ]]; then
    [[ "$main_root/$rel" -ef "$wt/$rel" && -r "$main_root/$rel" && -r "$wt/$rel" ]] && continue
    cmp -s -- "$main_root/$rel" "$wt/$rel" && continue
  fi
  printf '%s\n' "$rel"
  held=1
  ((ct > newest)) && newest=$ct
done <"$stats"
if $newest_flag && ((held)); then printf '# newest-ctime %s\n' "$newest"; fi
exit "$held"
