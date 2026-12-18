# GENERATED from lib/real-tool.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash
# Sourced by test suites that link, copy or wrap tools into a folder they then run as the whole PATH.

# Prints the path of the executable named $1 that the PATH search finds, skipping every PATH
# entry inside a folder named rm-guard, else /bin/$1. Returns 1, printing nothing, when neither
# exists. Claude Code puts an rm stand-in in such a folder first on an agent's PATH; it execs the
# next rm on PATH, so a wrapper of it in a folder that is the whole PATH execs it again, forever.
# Unlike command -v, it never prints a builtin, function or alias name.
real_tool::path() {
  local rest="$PATH:" entry kept="" found=""
  while [[ -n "$rest" ]]; do
    entry="${rest%%:*}"
    rest="${rest#*:}"
    [[ "/$entry/" == */rm-guard/* ]] || kept+="$entry:"
  done
  # type -P reads the hash table first; hash -r empties it where a PATH assignment alone may not.
  [[ -z "$kept" ]] || found="$(
    hash -r
    PATH="${kept%:}" type -P -- "$1"
  )"
  if [[ -z "$found" && -f "/bin/$1" && -x "/bin/$1" ]]; then
    found="/bin/$1"
  fi
  [[ -n "$found" ]] || return 1
  printf '%s\n' "$found"
}
