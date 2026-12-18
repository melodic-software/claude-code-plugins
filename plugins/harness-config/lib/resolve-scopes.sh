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
  local path="$1" base="${2:-/}" os physical
  [[ "${path//\\//}" != //* ]] || return 0
  case "${OSTYPE:-}" in
    msys* | cygwin*) os=windows path="${path//\\//}" base="${base//\\//}" ;;
    darwin*) os=darwin ;;
    linux*) os=linux ;;
    *) return 1 ;;
  esac
  if [[ "$path" == /* || ("$os" == windows && "$path" == [A-Za-z]:/*) ]]; then
    scopes::network_walk "$os" "" "$path"
    return
  fi
  [[ "$base" == /* || ("$os" == windows && "$base" == [A-Za-z]:/*) ]] || base="${PWD%/}/$base"
  physical="$base"
  [[ "$base" == //* ]] || physical="$(cd -P -- "$base" >/dev/null 2>&1 && pwd || printf '%s' "$base")"
  scopes::network_walk "$os" "$base" "$path" && return 0
  [[ "$physical" != "$base" ]] || return 1
  scopes::network_walk "$os" "$physical" "$path"
}

scopes::network_walk() {
  local os="$1" base="$2" path="$3" at="" climbed="" named part rest
  [[ "$os" != windows || "$base" != //* ]] || at=/
  for rest in "$base/" "$path/"; do
    named=""
    while [[ -n "$rest" ]]; do
      part="${rest%%/*}"
      rest="${rest#*/}"
      case "$part" in
        '' | .) ;;
        ..)
          [[ "$os" != windows || "$at" != //* || "$at" == //*/*/* ]] || return 0
          climbed="$climbed$named"
          at="${at%/*}"
          ;;
        *)
          named=1
          at="$at/$part"
          case "$os:${climbed:+1}$at" in
            windows:/[Pp][Rr][Oo][Cc] | windows:/'??' | windows:/[Dd][Ee][Vv]/[Ff][Dd]) return 0 ;;
            windows:1*/[Pp][Rr][Oo][Cc] | windows:1*/'??' | windows:1*/[Dd][Ee][Vv]/[Ff][Dd]) return 0 ;;
            darwin:/[Nn][Ee][Tt] | darwin:/[Nn][Ee][Tt][Ww][Oo][Rr][Kk]/[Ss][Ee][Rr][Vv][Ee][Rr][Ss]) return 0 ;;
            darwin:1*/[Nn][Ee][Tt] | darwin:1*/[Nn][Ee][Tt][Ww][Oo][Rr][Kk]/[Ss][Ee][Rr][Vv][Ee][Rr][Ss]) return 0 ;;
            darwin:/[Vv][Oo][Ll][Uu][Mm][Ee][Ss]/*/[Nn][Ee][Tt] | darwin:/[Vv][Oo][Ll][Uu][Mm][Ee][Ss]/*/[Nn][Ee][Tt][Ww][Oo][Rr][Kk]/[Ss][Ee][Rr][Vv][Ee][Rr][Ss]) return 0 ;;
            darwin:/[Ss][Yy][Ss][Tt][Ee][Mm]/[Vv][Oo][Ll][Uu][Mm][Ee][Ss]/*/[Nn][Ee][Tt] | darwin:/[Ss][Yy][Ss][Tt][Ee][Mm]/[Vv][Oo][Ll][Uu][Mm][Ee][Ss]/*/[Nn][Ee][Tt][Ww][Oo][Rr][Kk]/[Ss][Ee][Rr][Vv][Ee][Rr][Ss]) return 0 ;;
            linux:/net | linux:1*/net) return 0 ;;
            linux:/proc/*/root | linux:/proc/*/cwd | linux:1*/proc/*/root | linux:1*/proc/*/cwd) return 0 ;;
            *) ;;
          esac
          ;;
      esac
    done
  done
  return 1
}
