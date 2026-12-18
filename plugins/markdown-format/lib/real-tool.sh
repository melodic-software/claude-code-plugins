# GENERATED from lib/real-tool.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

# Claude Code's rm stand-in lives in an rm-guard folder and execs the next rm on PATH, so a test
# folder that wraps it and is the whole PATH would exec it forever.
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
