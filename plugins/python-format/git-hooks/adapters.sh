#!/bin/sh
# shellcheck shell=bash

# shellcheck disable=SC2034 # read by resolve-tool.sh
RT_PLUGIN=python-format
# shellcheck disable=SC2034 # read by resolve-tool.sh
RT_IDS=python
# shellcheck disable=SC2034 # read by the entries: the config names whose drift refuses a commit
RT_DRIFT_CONFIGS=".ruff.toml ruff.toml pyproject.toml"
PF_RUFF_SECTION='^[[:space:]]*\[tool\.ruff(\]|[.])'
PF_INSTALL='pip install ruff, or another method at https://docs.astral.sh/ruff/installation/'

rt_wants() {
  case "$1" in
    .githooks/*) return 1 ;;
    *.py | *.pyi) return 0 ;;
    *) return 1 ;;
  esac
}

pf__config_here() {
  [[ -f "$1/.ruff.toml" || -f "$1/ruff.toml" ]] && return 0
  [[ -f "$1/pyproject.toml" ]] && grep -qE "$PF_RUFF_SECTION" "$1/pyproject.toml" 2>/dev/null
}

pf__walk() {
  local dir="$1"
  while :; do
    PF_WALK_DIR="$dir"
    "$3" "$dir" "$2" && return 0
    [[ "$dir" == "$2" || "$dir" != */* ]] && return 1
    dir="${dir%/*}"
    [[ -n "$dir" ]] || return 1
  done
}

pf__venv_here() {
  local cand
  for cand in "$1/.venv/bin/ruff" "$1/.venv/Scripts/ruff.exe"; do
    if [[ -x "$cand" ]]; then
      [[ -z "$(rt_git -C "$1" ls-files -- ':(literal).venv' 2>/dev/null)" ]] || return 1
      PF_BIN="$cand"
      return 0
    fi
  done
  return 1
}

pf__dir() {
  local f="$1"
  [[ "$f" == /* || "$f" == [A-Za-z]:[\\/]* ]] || f="$2/$f"
  [[ "$f" == */* ]] && f="${f%/*}"
  printf '%s' "$f"
}

pf__config_dir() {
  if [[ "${PF_CONFIG_FOR:-}" != "$1|$2" ]]; then
    PF_CONFIG_DIR="" PF_CONFIG_FOUND=1
    pf__walk "$1" "$2" pf__config_here && PF_CONFIG_DIR="$PF_WALK_DIR" PF_CONFIG_FOUND=0
    PF_CONFIG_FOR="$1|$2"
  fi
  return "$PF_CONFIG_FOUND"
}

pf__ruff() {
  if [[ "${PF_BIN_ROOT:-}" != "$2" ]]; then
    pf__walk "$1" "$2" pf__venv_here || PF_BIN=ruff
    PF_BIN_ROOT="$2"
  fi
  RT_BIN="$PF_BIN"
}

pf__detail() {
  local name rel="${1#"$2"}"
  rel="${rel#/}"
  for name in .ruff.toml ruff.toml pyproject.toml; do
    [[ -f "$1/$name" ]] && break
  done
  local bin="${RT_BIN#"$2"/}"
  [[ "$bin" == ruff ]] && bin="ruff on PATH"
  RT_DETAIL="config ${rel:+$rel/}$name; binary $bin"
}

# shellcheck disable=SC2034 # RT_* are read by resolve-tool.sh and the entries
rt_adapter() {
  local dir
  dir="$(pf__dir "$2" "$3")"
  pf__config_dir "$dir" "$3" || return 1
  pf__ruff "$dir" "$3"
  pf__detail "$PF_CONFIG_DIR" "$3"
  RT_ADAPTER=ruff RT_TOOL=ruff RT_DIR="$3" RT_INSTALL="$PF_INSTALL"
  # shellcheck disable=SC2016 # the command text sh -c expands, with RT_BIN and the files
  case "$1" in
    format)
      RT_SCRIPT='"$RT_BIN" check --fix-only --fixable I --no-unsafe-fixes --force-exclude --no-cache --quiet -- "$@"; "$RT_BIN" format --force-exclude --no-cache --quiet -- "$@"'
      ;;
    *) RT_SCRIPT='"$RT_BIN" check --no-fix --output-format concise --force-exclude --no-cache --quiet -- "$@"' ;;
  esac
}

# shellcheck disable=SC2034 # RT_* are read by resolve-tool.sh
rt_adapter_in_repo() {
  local f config_dir="$2"
  if ! pf__config_here "$2"; then
    while IFS= read -r f; do
      [[ "${f##*/}" != pyproject.toml ]] && break
      grep -qE "$PF_RUFF_SECTION" "$2/$f" 2>/dev/null && break
      f=""
    done < <(rt_git -C "$2" ls-files -- ':(glob)**/.ruff.toml' ':(glob)**/ruff.toml' ':(glob)**/pyproject.toml' 2>/dev/null)
    if [[ -z "${f:-}" ]]; then
      RT_DETAIL="no Ruff config"
      [[ -f "$2/pyproject.toml" ]] && RT_DETAIL="no Ruff config: pyproject.toml has no [tool.ruff] section"
      return 1
    fi
    [[ "$f" == */* ]] && config_dir="$2/${f%/*}"
  fi
  pf__ruff "$2" "$2"
  RT_ADAPTER=ruff RT_TOOL=ruff
  pf__detail "$config_dir" "$2"
}

rt_config_counts() {
  [[ "${1##*/}" == pyproject.toml ]] || return 0
  grep -qE "$PF_RUFF_SECTION" "$1" 2>/dev/null && return 0
  grep -qE "$PF_RUFF_SECTION" < <(rt_git show ":$1" 2>/dev/null)
}

rt_lint_index() {
  rt_git show ":$1" 2>/dev/null |
    (cd "$RT_DIR" && "$RT_BIN" check --no-fix --output-format concise --force-exclude --no-cache --quiet --stdin-filename "$1" -)
  return "${PIPESTATUS[1]}"
}
