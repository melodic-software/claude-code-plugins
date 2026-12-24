#!/usr/bin/env bash
# shellcheck shell=bash

lexical_resolve_to() {
  local rest="$2/" seg prefix=""
  [[ "$2" == /* ]] && prefix="/"
  local -a out=()
  while [[ -n "$rest" ]]; do
    seg="${rest%%/*}"
    rest="${rest#*/}"
    case "$seg" in
      '' | '.') continue ;;
      '..')
        ((${#out[@]})) || return 1
        out=("${out[@]:0:${#out[@]}-1}")
        ;;
      *) out+=("$seg") ;;
    esac
  done
  local IFS=/
  printf -v "$1" '%s%s' "$prefix" "${out[*]-}"
}
