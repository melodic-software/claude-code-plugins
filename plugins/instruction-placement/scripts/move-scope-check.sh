#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
move-scope-check.sh: fail when one applied move touched a path it did not declare.

Usage:
  move-scope-check.sh snapshot --root <dir>
  move-scope-check.sh check --root <dir> --source <path> [--destination <path>]
                            [--index <path>] [--shim <path>] [--before <snapshot>]

snapshot prints the worktree's changed paths (staged, unstaged and untracked)
with a content hash each, one "<hash><TAB><path>" line per path. Take one
before a move when earlier moves are still uncommitted.

check lists the same paths now. A path counts as touched by this move when it
is changed now and was not in --before with the same content, or was in
--before and no longer is. Every touched path must be one of the declared
repository-relative paths; each other one is printed "out-of-scope <path>".
Without --before the tree is compared with HEAD alone.

Exit: 0 in scope; 1 an out-of-scope path; 2 usage, no checkout, or an
unreadable snapshot.
EOF
}

die() {
  echo "move-scope-check: $1" >&2
  exit 2
}

[[ $# -gt 0 ]] || {
  usage >&2
  exit 2
}
case "$1" in
  -h | --help)
    usage
    exit 0
    ;;
  snapshot | check) MODE="$1" ;;
  *) die "unknown subcommand: $1 (snapshot or check)" ;;
esac
shift

ROOT="" BEFORE="" DECLARED=()
normalize() {
  local p="$1"
  while [[ "$p" == ./* ]]; do p="${p#./}"; done
  [[ -n "$p" && "$p" != /* && "$p" != *$'\n'* && "$p" != *$'\t'* ]] || return 1
  case "/$p/" in
    */../* | */./*) return 1 ;;
    *) ;;
  esac
  printf '%s' "$p"
}
while [[ $# -gt 0 ]]; do
  [[ $# -ge 2 ]] || die "$1 needs a value"
  case "$MODE:$1" in
    *:--root) ROOT="$2" ;;
    check:--before) BEFORE="$2" ;;
    check:--source | check:--destination | check:--index | check:--shim)
      p="$(normalize "$2")" || die "$1 must be a path inside the repository (got: $2)"
      [[ "$1" != --source ]] || HAVE_SOURCE=1
      DECLARED+=("$p")
      ;;
    *) die "unknown argument for $MODE: $1" ;;
  esac
  shift 2
done

[[ -n "$ROOT" ]] || die "--root is required"
TOP="$(git -C "$ROOT" rev-parse --show-toplevel 2>/dev/null)" || die "not a git checkout: $ROOT"
[[ "$MODE" == snapshot || -n "${HAVE_SOURCE:-}" ]] || die "--source is required"
[[ -z "$BEFORE" || (-f "$BEFORE" && -r "$BEFORE") ]] || die "cannot read the snapshot: $BEFORE"

changed() {
  local rec path hash
  git -C "$TOP" status --porcelain=v1 -z --untracked-files=all --no-renames |
    while IFS= read -r -d '' rec; do
      path="${rec:3}"
      [[ "$path" != *$'\n'* && "$path" != *$'\t'* ]] || {
        echo "move-scope-check: unsupported path name: $path" >&2
        exit 2
      }
      if [[ -f "$TOP/$path" || -L "$TOP/$path" ]]; then
        hash="$(git -C "$TOP" hash-object -- "$path")" || exit 2
      elif [[ -d "$TOP/$path" ]]; then
        hash=dir
      else
        hash=-
      fi
      printf '%s\t%s\n' "$hash" "$path"
    done
}

NOW="$(changed)" || die "git status failed in $TOP"
if [[ "$MODE" == snapshot ]]; then
  [[ -z "$NOW" ]] || printf '%s\n' "$NOW"
  exit 0
fi

TOUCHED=()
if [[ -n "$NOW" ]]; then
  while IFS= read -r line; do
    if [[ -z "$BEFORE" ]] || ! grep -Fxq -- "$line" "$BEFORE"; then
      TOUCHED+=("${line#*$'\t'}")
    fi
  done <<<"$NOW"
fi
if [[ -n "$BEFORE" ]]; then
  NOW_PATHS="$(cut -f2- <<<"$NOW")"
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -n "$line" ]] || continue
    [[ "$line" == *$'\t'* ]] || die "malformed snapshot line: $line"
    path="${line#*$'\t'}"
    grep -Fxq -- "$path" <<<"$NOW_PATHS" || TOUCHED+=("$path")
  done <"$BEFORE"
fi

OUT=0
for path in ${TOUCHED[@]+"${TOUCHED[@]}"}; do
  scope=out-of-scope
  for d in "${DECLARED[@]}"; do
    [[ "$path" != "$d" ]] || scope=in-scope
  done
  [[ $scope == in-scope ]] || OUT=$((OUT + 1))
  printf '%s %s\n' "$scope" "$path"
done
if [[ $OUT -gt 0 ]]; then
  echo "move-scope-check: $OUT path(s) outside this move's declared scope" >&2
  exit 1
fi
echo "ok: ${#TOUCHED[@]} path(s) touched, all declared"
