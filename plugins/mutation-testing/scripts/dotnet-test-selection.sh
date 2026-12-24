#!/usr/bin/env bash
set -uo pipefail
shopt -s nullglob

self=dotnet-test-selection.sh
script_dir="$(dirname "${BASH_SOURCE[0]}")"
if (($# == 0)); then
  printf 'usage: %s <test file>...\n' "$self" >&2
  exit 2
fi
cwd="$(pwd -P)" || exit 2

classes_of() {
  awk -f "$script_dir/dotnet-test-classes.awk" <"$1"
}

project_of() {
  local f="$1" dir="$2" found
  while :; do
    found=("$dir"/*.csproj)
    if ((${#found[@]} > 1)); then
      printf '%s: %s: more than one project in %s\n' "$self" "$f" "$dir" >&2
      return 1
    fi
    if ((${#found[@]} == 1)); then
      printf '%s' "${found[0]}"
      return 0
    fi
    if [[ "$dir" == / ]]; then
      printf '%s: %s: no *.csproj in its directory or any above it\n' "$self" "$f" >&2
      return 1
    fi
    dir="${dir%/*}"
    [[ -n "$dir" ]] || dir=/
  done
}

quote() {
  local s="'" q="'\\''"
  printf "'%s'" "${1//"$s"/$q}"
}

declare -a order=()
declare -A terms=() seen=()
fail=0
for f in "$@"; do
  if [[ ! -f "$f" || ! -r "$f" ]]; then
    printf '%s: cannot read %s\n' "$self" "$f" >&2
    fail=1
    continue
  fi
  if ! dir="$(CDPATH='' cd -- "$(dirname -- "$f")" && pwd -P)"; then
    printf '%s: cannot resolve the directory of %s\n' "$self" "$f" >&2
    fail=1
    continue
  fi
  if ! proj="$(project_of "$f" "$dir")"; then
    fail=1
    continue
  fi
  if ! classes="$(classes_of "$f")"; then
    printf '%s: cannot parse %s\n' "$self" "$f" >&2
    fail=1
    continue
  fi
  if [[ -z "$classes" ]]; then
    printf '%s: %s declares no top-level class\n' "$self" "$f" >&2
    fail=1
    continue
  fi
  if [[ -z "${terms[$proj]+x}" ]]; then
    order+=("$proj")
    terms["$proj"]=""
  fi
  while IFS=$'\t' read -r name generic nested; do
    filter="FullyQualifiedName~$name"
    if [[ "$generic" == 1 ]]; then
      want=("$filter")
    elif [[ "$nested" == 1 ]]; then
      want=("$filter." "$filter+")
    else
      want=("$filter.")
    fi
    for term in "${want[@]}"; do
      key="$proj"$'\t'"$term"
      [[ -z "${seen[$key]:-}" ]] || continue
      seen["$key"]=1
      terms["$proj"]+="${terms[$proj]:+|}$term"
    done
  done <<<"$classes"
done
((fail)) && exit 1

for proj in "${order[@]}"; do
  shown="$proj"
  [[ "$proj" != "$cwd"/* ]] || shown="${proj#"$cwd"/}"
  printf '%s --filter %s\n' "$(quote "$shown")" "$(quote "${terms[$proj]}")"
done
