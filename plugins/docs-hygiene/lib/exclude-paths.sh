#!/usr/bin/env bash
# Shared exclude_paths loader and glob matcher for docs-hygiene scanners.
# shellcheck shell=bash

EXCLUDE_PATHS_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=config-root.sh
source "$EXCLUDE_PATHS_LIB_DIR/config-root.sh"

EXCLUDE_PATHS_ROOT=""
EXCLUDE_PATHS_REALROOT=""
EXCLUDE_PATHS_PATTERNS=()
EXCLUDE_PATHS_REGEXES=()

exclude_paths_reset() {
  EXCLUDE_PATHS_ROOT=""
  EXCLUDE_PATHS_REALROOT=""
  EXCLUDE_PATHS_PATTERNS=()
  EXCLUDE_PATHS_REGEXES=()
}

exclude_paths_glob_to_ere() {
  local pat="$1"
  while [[ "$pat" == ./* ]]; do pat="${pat#./}"; done
  while [[ "$pat" == /* ]]; do pat="${pat#/}"; done
  [[ "$pat" == */ ]] && pat="${pat}**"
  local i=0 len=${#pat} re='^' ch rest cls j
  while ((i < len)); do
    rest="${pat:i}"
    if [[ "$rest" == "/**/"* ]]; then
      re+='(/.*)?/'
      i=$((i + 4))
      continue
    fi
    if [[ "$rest" == "**/"* && ($i -eq 0 || "${pat:i-1:1}" == "/") ]]; then
      re+='(.*/)?'
      i=$((i + 3))
      continue
    fi
    if [[ "$rest" == "/**" && $((i + 3)) -eq $len ]]; then
      re+='/.*'
      i=$((i + 3))
      continue
    fi
    if [[ "$rest" == "**"* ]]; then
      re+='.*'
      i=$((i + 2))
      continue
    fi
    ch="${pat:i:1}"
    case "$ch" in
      '*') re+='[^/]*' ;;
      '?') re+='[^/]' ;;
      '[')
        j=$((i + 1))
        [[ $j -lt $len && ("${pat:j:1}" == '!' || "${pat:j:1}" == '^') ]] && j=$((j + 1))
        [[ $j -lt $len && "${pat:j:1}" == ']' ]] && j=$((j + 1))
        while ((j < len)) && [[ "${pat:j:1}" != ']' ]]; do
          j=$((j + 1))
        done
        if ((j < len)); then
          cls="${pat:i+1:j-i-1}"
          [[ "$cls" == '!'* ]] && cls="^${cls#!}"
          re+="[${cls}]"
          i=$j
        else
          re+='\['
        fi
        ;;
      '.' | '+' | '(' | ')' | '{' | '}' | '^' | '$' | '|' | "\\" | ']')
        re+="\\${ch}"
        ;;
      *) re+="$ch" ;;
    esac
    i=$((i + 1))
  done
  re+='$'
  printf '%s' "$re"
}

exclude_paths_resolve_config_file() {
  local root="$1" home="" rc=0
  if [[ -x "$EXCLUDE_PATHS_LIB_DIR/resolve-convention-home.sh" || -f "$EXCLUDE_PATHS_LIB_DIR/resolve-convention-home.sh" ]]; then
    home="$(bash "$EXCLUDE_PATHS_LIB_DIR/resolve-convention-home.sh" --root "$root" 2>/dev/null)" || rc=$?
    case "$rc" in
      0) ;;
      1 | 4) home="docs/conventions" ;;
      5) return 1 ;;
      *) home="docs/conventions" ;;
    esac
  else
    home="docs/conventions"
  fi
  printf '%s/%s/docs-hygiene.yaml' "${root%/}" "$home"
}

exclude_paths_load() {
  local root="${1:-}"
  exclude_paths_reset
  [[ -n "$root" && -d "$root" ]] || return 0
  [[ "$(config_root_classify "$root")" == repo ]] || return 0

  EXCLUDE_PATHS_ROOT="${root%/}"
  EXCLUDE_PATHS_REALROOT="$(cd "$root" 2>/dev/null && pwd -P)" || EXCLUDE_PATHS_REALROOT="$EXCLUDE_PATHS_ROOT"
  EXCLUDE_PATHS_REALROOT="${EXCLUDE_PATHS_REALROOT%/}"

  local cfg=""
  cfg="$(exclude_paths_resolve_config_file "$EXCLUDE_PATHS_ROOT")" || return 0
  [[ -f "$cfg" ]] || return 0

  local records=""
  if ! records="$(LC_ALL=C awk -v STRICT=1 -f "$EXCLUDE_PATHS_LIB_DIR/yaml-subset.awk" <"$cfg" 2>/dev/null)"; then
    printf 'docs-hygiene: WARN %s: exclude_paths dropped (file does not parse)\n' "$cfg" >&2
    return 0
  fi

  local key val invalid=0
  local -a raw_patterns=()
  while IFS=$'\t' read -r key val; do
    [[ -n "$key" ]] || continue
    if [[ "$key" == "exclude_paths" ]]; then
      invalid=1
      break
    fi
    if [[ "$key" == exclude_paths.* ]]; then
      local idx="${key#exclude_paths.}"
      if [[ ! "$idx" =~ ^[0-9]+$ || -z "$val" ]]; then
        invalid=1
        break
      fi
      raw_patterns+=("$val")
    fi
  done <<<"$records"

  if ((invalid)); then
    printf 'docs-hygiene: WARN %s: exclude_paths dropped (must be a list of non-empty glob strings)\n' "$cfg" >&2
    return 0
  fi

  local p
  for p in ${raw_patterns[@]+"${raw_patterns[@]}"}; do
    EXCLUDE_PATHS_PATTERNS+=("$p")
    EXCLUDE_PATHS_REGEXES+=("$(exclude_paths_glob_to_ere "$p")")
  done
  return 0
}

_exclude_paths_lexical_norm() {
  local raw="$1" seg="" last=0 joined=""
  local -a parts=() out=()
  local IFS='/'
  read -r -a parts <<<"$raw"
  for seg in ${parts[@]+"${parts[@]}"}; do
    case "$seg" in
      '' | '.') continue ;;
      '..')
        if ((${#out[@]} > 0)); then
          last=$((${#out[@]} - 1))
          unset "out[$last]"
          out=(${out[@]+"${out[@]}"})
        fi
        ;;
      *) out+=("$seg") ;;
    esac
  done
  if ((${#out[@]} == 0)); then
    printf '/'
  else
    printf -v joined '/%s' "${out[@]}"
    printf '%s' "$joined"
  fi
}

exclude_paths_relpath() {
  local p="$1" abs="" base_dir="" base_name="" real_dir=""
  [[ -n "$EXCLUDE_PATHS_ROOT" ]] || return 1
  if [[ "$p" == /* ]]; then
    abs="$p"
  else
    abs="${PWD%/}/${p#./}"
  fi
  if [[ "$abs" == *'/..'* || "$abs" == *'/./'* || "$abs" == *'/.' || "$abs" == *'//'* ]]; then
    base_name="${abs##*/}"
    if [[ "$base_name" == "." || "$base_name" == ".." ]]; then
      if [[ -d "$abs" ]] && real_dir="$(cd "$abs" 2>/dev/null && pwd -P)"; then
        abs="$real_dir"
      else
        abs="$(_exclude_paths_lexical_norm "$abs")"
      fi
    else
      base_dir="$(dirname -- "$abs")"
      if [[ -d "$base_dir" ]] && real_dir="$(cd "$base_dir" 2>/dev/null && pwd -P)"; then
        abs="${real_dir%/}/${base_name}"
      else
        abs="$(_exclude_paths_lexical_norm "$abs")"
      fi
    fi
  fi

  if [[ "$abs" == "$EXCLUDE_PATHS_ROOT"/* ]]; then
    printf '%s' "${abs#"$EXCLUDE_PATHS_ROOT"/}"
    return 0
  fi
  if [[ "$abs" == "$EXCLUDE_PATHS_REALROOT"/* ]]; then
    printf '%s' "${abs#"$EXCLUDE_PATHS_REALROOT"/}"
    return 0
  fi
  base_dir="$(dirname -- "$abs")"
  if [[ -d "$base_dir" ]]; then
    real_dir="$(cd "$base_dir" 2>/dev/null && pwd -P)" || return 1
    abs="${real_dir%/}/${abs##*/}"
    if [[ "$abs" == "$EXCLUDE_PATHS_REALROOT"/* ]]; then
      printf '%s' "${abs#"$EXCLUDE_PATHS_REALROOT"/}"
      return 0
    fi
  fi
  return 1
}

exclude_paths_is_excluded() {
  local target="$1" rel="" re=""
  ((${#EXCLUDE_PATHS_REGEXES[@]})) || return 1
  rel="$(exclude_paths_relpath "$target")" || return 1
  while [[ "$rel" == ./* ]]; do rel="${rel#./}"; done
  for re in "${EXCLUDE_PATHS_REGEXES[@]}"; do
    if [[ "$rel" =~ $re ]]; then
      return 0
    fi
  done
  return 1
}
