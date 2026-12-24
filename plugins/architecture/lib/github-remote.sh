#!/usr/bin/env bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'github-remote.sh: source this file; it is not a command\n' >&2
  exit 2
fi

REMOTE_HOST=""
REMOTE_PATH=""
split_remote_url() {
  local url="$1" scheme=0
  REMOTE_HOST=""
  REMOTE_PATH=""
  if [[ "$url" == *://* ]]; then
    scheme=1
    url="${url#*://}"
  fi
  [[ "${url%%/*}" == *@* ]] && url="${url#*@}"
  if [[ $scheme -eq 1 ]]; then
    [[ "$url" == */* ]] || return 1
    REMOTE_HOST="${url%%/*}"
    REMOTE_PATH="${url#*/}"
  else
    [[ "${url%%/*}" == *:* ]] || return 1
    REMOTE_HOST="${url%%:*}"
    REMOTE_PATH="${url#*:}"
  fi
  [[ -n "$REMOTE_HOST" ]]
}

github_remote_path() {
  local url="${1-}" path result=1 had_nocase=0
  url="${url%/}"
  url="${url%.git}"
  [[ "$url" == [Ff][Ii][Ll][Ee]://* ]] && return 1
  split_remote_url "$url" || return 1
  path="$REMOTE_PATH"
  while [[ "$path" == /* ]]; do
    path="${path#/}"
  done
  shopt -q nocasematch && had_nocase=1
  shopt -s nocasematch
  [[ "$REMOTE_HOST" =~ ^(www\.)?github\.com(:[0-9]*)?$ ]] && result=0
  [[ $had_nocase -eq 1 ]] || shopt -u nocasematch
  [[ $result -eq 0 && -n "$path" ]] || return 1
  printf '%s' "$path"
}

github_repo_name() {
  local path repo
  path="$(github_remote_path "${1-}")" || return 1
  repo="${path#*/}"
  repo="${repo%%/*}"
  [[ -n "$repo" && "$repo" != "$path" ]] || return 1
  printf '%s' "$repo"
}
