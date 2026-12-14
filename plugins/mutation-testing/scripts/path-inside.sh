#!/usr/bin/env bash
# Exit 0 = every path resolves inside the root.
# Exit 1 = at least one path is outside or names no file.
# Exit 2 = usage error, or an unreadable root or paths file.

set -uo pipefail

usage() {
  cat <<'EOF'
Check that repository-relative paths resolve inside a checkout, following symbolic links.

Usage:
  bash path-inside.sh [--] <checkout-root> <paths-file>
  bash path-inside.sh --help

  <checkout-root>  the checkout the paths must stay inside
  <paths-file>     one path per line; line N is reported as N

Prints `inside N <path>`, `outside N <path>` or `missing N <path>` per line, then `lines N`.
A line holding any control character, a carriage return included, is outside; a path inside the
checkout that resolves to no regular file (the root, a directory) is missing.
Exit 0 = every path is inside; 1 = a path is outside or missing; 2 = usage error.
EOF
}

die() {
  printf 'path-inside: %s\n' "$1" >&2
  exit 2
}

args=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      args+=("$@")
      break
      ;;
    -?*) die "unknown argument: $1" ;;
    *)
      args+=("$1")
      shift
      ;;
  esac
done

[[ ${#args[@]} -eq 2 ]] || die "need <checkout-root> <paths-file>; see --help"
root_p="$(CDPATH='' cd -- "${args[0]}" 2>/dev/null && pwd -P)" || die "checkout root is not a directory: ${args[0]}"
[[ -f "${args[1]}" && -r "${args[1]}" ]] || die "paths file is not readable: ${args[1]}"

lexically_contained() {
  local p="$1" seg
  [[ -n "$p" ]] || return 1
  case "$p" in
    /* | ~* | *\\*) return 1 ;;
    *) ;;
  esac
  [[ "$p" =~ ^[A-Za-z]: ]] && return 1
  local -a segs
  IFS=/ read -r -a segs <<<"$p"
  for seg in "${segs[@]}"; do
    [[ "$seg" != ".." ]] || return 1
  done
  return 0
}

resolve() {
  local t="$1" dir base
  dir="$(CDPATH='' cd -- "$(dirname -- "$t")" 2>/dev/null && pwd -P)" || return 1
  base="$(basename -- "$t")"
  if [[ -L "$dir/$base" ]]; then
    command -v realpath >/dev/null 2>&1 || return 1
    realpath -- "$dir/$base" 2>/dev/null || return 1
  else
    printf '%s\n' "$dir/$base"
  fi
}

n=0
bad=0
while IFS= read -r path || [[ -n "$path" ]]; do
  n=$((n + 1))
  if [[ "$path" == *[[:cntrl:]]* ]] || ! lexically_contained "$path"; then
    printf 'outside %d %s\n' "$n" "$path"
    bad=1
    continue
  fi
  target="$root_p/$path"
  if [[ ! -e "$target" ]]; then
    if [[ -L "$target" ]]; then
      printf 'outside %d %s\n' "$n" "$path"
    else
      printf 'missing %d %s\n' "$n" "$path"
    fi
    bad=1
    continue
  fi
  resolved="$(resolve "$target")" || resolved=""
  case "$resolved" in
    "$root_p"/*)
      if [[ -f "$resolved" ]]; then
        printf 'inside %d %s\n' "$n" "$path"
      else
        printf 'missing %d %s\n' "$n" "$path"
        bad=1
      fi
      ;;
    *)
      printf 'outside %d %s\n' "$n" "$path"
      bad=1
      ;;
  esac
done <"${args[1]}"

printf 'lines %d\n' "$n"
exit "$bad"
