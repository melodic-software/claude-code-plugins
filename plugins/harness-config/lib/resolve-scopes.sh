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
  local rest="${1//\\//}" base="${2:-}" at="" part depth=0 on_share=0
  base="${base//\\//}"
  [[ "$rest" != //* ]] || return 0
  case "${OSTYPE:-}" in
    msys* | cygwin*) ;;
    *) return 1 ;;
  esac
  if [[ "$rest" != /* && "$rest" != [A-Za-z]:/* ]]; then
    [[ "$base" != //* ]] || on_share=1
    rest="$base/$rest"
  fi
  rest="$rest/"
  while [[ -n "$rest" ]]; do
    part="${rest%%/*}"
    rest="${rest#*/}"
    case "$part" in
      '' | .) continue ;;
      ..)
        [[ $on_share -eq 0 || $depth -gt 2 ]] || return 0
        at="${at%/*}"
        [[ $depth -eq 0 ]] || depth=$((depth - 1))
        ;;
      *)
        at="$at/$part"
        depth=$((depth + 1))
        ;;
    esac
    [[ $on_share -eq 0 ]] || continue
    case "$at" in
      /[Pp][Rr][Oo][Cc] | /'??' | /[Dd][Ee][Vv]/[Ff][Dd]) return 0 ;;
      *) ;;
    esac
  done
  return 1
}
