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

physical_dir() {
  local out
  out="$(CDPATH='' cd -P -- "$1" 2>/dev/null && pwd -P && printf x)" || return 1
  out="${out%x}"
  PHYS="${out%$'\n'}"
  [[ "$PHYS" != *[[:cntrl:]]* ]]
}

[[ ${#args[@]} -eq 2 ]] || die "need <checkout-root> <paths-file>; see --help"
physical_dir "${args[0]}" || die "checkout root is not a directory: ${args[0]}"
root_p="$PHYS"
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
  local t="$1" base out
  base="${t##*/}"
  physical_dir "${t%/*}" || return 1
  RESOLVED="$PHYS/$base"
  if [[ -L "$RESOLVED" ]]; then
    command -v realpath >/dev/null 2>&1 || return 1
    out="$(realpath -- "$RESOLVED" 2>/dev/null && printf x)" || return 1
    out="${out%x}"
    RESOLVED="${out%$'\n'}"
  fi
  [[ "$RESOLVED" != *[[:cntrl:]]* ]]
}

existing_ancestor_inside() {
  local d="${1%/*}" out hops=0
  while [[ -n "$d" && ! -d "$d" ]]; do
    if [[ -L "$d" ]]; then
      hops=$((hops + 1))
      ((hops <= 40)) || return 1
      out="$(readlink -- "$d" 2>/dev/null && printf x)" || return 1
      out="${out%x}"
      out="${out%$'\n'}"
      [[ -n "$out" && "$out" != *[[:cntrl:]]* ]] || return 1
      [[ "$out" == /* ]] || out="${d%/*}/$out"
      d="$out"
      continue
    fi
    [[ "${d##*/}" != ".." ]] || return 1
    d="${d%/*}"
  done
  physical_dir "${d:-/}" || return 1
  [[ "$PHYS" == "$root_p" || "$PHYS" == "$root_p"/* ]]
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
    if [[ ! -L "$target" ]] && existing_ancestor_inside "$target"; then
      printf 'missing %d %s\n' "$n" "$path"
    else
      printf 'outside %d %s\n' "$n" "$path"
    fi
    bad=1
    continue
  fi
  resolved=""
  ! resolve "$target" || resolved="$RESOLVED"
  case "$resolved" in
    "$root_p" | "$root_p"/*)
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
