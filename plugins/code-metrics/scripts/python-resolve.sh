#!/usr/bin/env bash
# shellcheck shell=bash

export NODEFAULTCURRENTDIRECTORYINEXEPATH=1

cm_py_lf() {
  "${CM_PY_NATIVE[@]}" "$@" | sed $'s/\r$//'
  return "${PIPESTATUS[0]}"
}

# PY is consumed by the sourcing script, not here.
# shellcheck disable=SC2034
cm_resolve_python() {
  if ((BASH_VERSINFO[0] < 4)); then
    printf 'code-metrics needs bash 4 or later (this is %s); macOS: brew install bash; Windows: run under Git Bash\n' "$BASH_VERSION" >&2
    return 2
  fi
  local floor candidate resolved probe
  floor="$(sed -n 's/^MIN_PYTHON = //p' "${BASH_SOURCE[0]%/*}/python_floor.py")"
  CM_PYTHON_FLOOR="$(sed -E 's/^\((3), ([0-9]+)\) if .* else \((3), ([0-9]+)\)$/\3.\4+ (\1.\2+ on Windows)/' <<<"$floor")"
  export CM_PYTHON_FLOOR
  CM_PYTHON_MISSING="Python $CM_PYTHON_FLOOR not found (tried python3, python, py -3): install it from https://www.python.org/downloads/ and run again"
  probe="import sys; print('ok'); raise SystemExit(sys.version_info < ($floor))"
  PY=()
  CM_PY_NATIVE=()
  for candidate in python3 python; do
    resolved="$(command -v "$candidate" 2>/dev/null)" || continue
    [[ "${resolved,,}" == *windowsapps* && ! -s "$resolved" ]] && continue
    _cm_probe "$probe" "$candidate" && return 0
  done
  command -v py >/dev/null 2>&1 && _cm_probe "$probe" py -3
}

# shellcheck disable=SC2034
_cm_probe() {
  local probe="$1" lines
  shift
  # mapfile needs bash 4.0; bash 3.2 lacks it.
  # https://cgit.git.savannah.gnu.org/cgit/bash.git/plain/NEWS
  mapfile -t lines < <(
    "$@" -I -c "$probe" 2>/dev/null
    printf '%s\n' "$?"
  )
  [[ "${lines[${#lines[@]} - 1]}" == 0 ]] || return 1
  CM_PY_NATIVE=("$@")
  if [[ "${lines[0]}" == *$'\r' ]]; then
    PY=(cm_py_lf)
  else
    PY=("$@")
  fi
}
