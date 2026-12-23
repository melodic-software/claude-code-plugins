#!/usr/bin/env bash
# Sourced: GitHub remote-URL identity, shared by the audit that records it and the apply that rechecks it.

lower() {
  local text="$1" i upper=ABCDEFGHIJKLMNOPQRSTUVWXYZ letters=abcdefghijklmnopqrstuvwxyz
  for ((i = 0; i < 26; i++)); do
    text="${text//${upper:i:1}/${letters:i:1}}"
  done
  printf '%s' "$text"
}

# shellcheck disable=SC2034 # PARSED_KEY and PARSED_SLUG are outputs that the sourcing script reads
parse_github_url() {
  local url="$1" rest authority path host
  PARSED_KEY=""
  PARSED_SLUG=""
  if [[ "$url" == *://* ]]; then
    rest="${url#*://}"
    authority="${rest%%/*}"
    path="${rest#*/}"
    host="${authority##*@}"
    host="${host%%:*}"
  elif [[ "$url" =~ ^[^@]+@([^:]+):(.+)$ ]]; then
    host="${BASH_REMATCH[1]}"
    path="${BASH_REMATCH[2]}"
  else
    return 1
  fi
  host="$(lower "$host")"
  path="${path#/}"
  path="${path%/}"
  path="${path%.git}"
  [[ "$host" == "github.com" && "$path" =~ ^[^/]+/[^/]+$ ]] || return 1
  PARSED_SLUG="$path"
  PARSED_KEY="github.com/$(lower "$path")"
}
