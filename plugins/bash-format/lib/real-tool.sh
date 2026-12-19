# GENERATED from lib/real-tool.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash
real_tool::path() {
  local rest="$PATH:" entry path_without_rm_guard="" found=""
  while [[ -n "$rest" ]]; do
    entry="${rest%%:*}"
    rest="${rest#*:}"
    [[ "/$entry/" == */rm-guard/* ]] || path_without_rm_guard+="$entry:"
  done
  [[ -z "$path_without_rm_guard" ]] || found="$(
    hash -r
    PATH="${path_without_rm_guard%:}" type -P -- "$1"
  )"
  if [[ -z "$found" && -f "/bin/$1" && -x "/bin/$1" ]]; then
    found="/bin/$1"
  fi
  [[ -n "$found" ]] || return 1
  printf '%s\n' "$found"
}
