# shellcheck shell=bash

# printf -v, not a `local -n` nameref: namerefs need bash 4.3, and macOS ships bash 3.2.
# https://tiswww.case.edu/php/chet/bash/NEWS
scopes::project_root_to() {
  local _scopes_root
  if [[ -n "${2:-}" ]]; then
    printf -v "$1" '%s' "$2"
    return 0
  fi
  _scopes_root="$(git rev-parse --show-toplevel 2>/dev/null)"
  _scopes_root="${_scopes_root//$'\r'/}"
  printf -v "$1" '%s' "${_scopes_root:-${CLAUDE_PROJECT_DIR:-$PWD}}"
}

scopes::user_dir_to() {
  printf -v "$1" '%s' "${2:-${CLAUDE_CONFIG_DIR:-${HOME:+$HOME/.claude}}}"
}

scopes::installed_registry_to() {
  printf -v "$1" '%s' "${2:-${3:+$3/plugins/installed_plugins.json}}"
}

scopes::network_path() {
  local path="${1//\\//}" base="${2//\\//}" at="" climbed="" named part rest
  [[ "$path" != //* ]] || return 0
  case "${OSTYPE:-}" in
    msys* | cygwin*) ;;
    *) return 1 ;;
  esac
  if [[ "$path" == /* || "$path" == [A-Za-z]:/* ]]; then
    base=""
  else
    [[ "$base" == //* ]] || base="$(cd -P -- "${base:-/}" >/dev/null 2>&1 && pwd || printf '%s' "$base")"
    [[ "$base" != //* ]] || at=/
  fi
  for rest in "$base/" "$path/"; do
    named=""
    while [[ -n "$rest" ]]; do
      part="${rest%%/*}"
      rest="${rest#*/}"
      case "$part" in
        '' | .) ;;
        ..)
          [[ "$at" != //* || "$at" == //*/*/* ]] || return 0
          climbed="$climbed$named"
          at="${at%/*}"
          ;;
        *)
          named=1
          at="$at/$part"
          case "${climbed:+1}$at" in
            /[Pp][Rr][Oo][Cc] | /'??' | /[Dd][Ee][Vv]/[Ff][Dd]) return 0 ;;
            1*/[Pp][Rr][Oo][Cc] | 1*/'??' | 1*/[Dd][Ee][Vv]/[Ff][Dd]) return 0 ;;
            *) ;;
          esac
          ;;
      esac
    done
  done
  return 1
}
