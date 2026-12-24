# shellcheck shell=bash

python_probe::find_to() {
  local _pp_floor="$2" _pp_candidate _pp_resolved _pp_lower
  printf -v "$1" '%s' ""
  for _pp_candidate in python3 python; do
    _pp_resolved="$(command -v "$_pp_candidate" 2>/dev/null)" || continue
    _pp_lower="$(printf '%s' "$_pp_resolved" | tr '[:upper:]' '[:lower:]')"
    if [[ "$_pp_lower" == *windowsapps* && ! -s "$_pp_resolved" ]]; then
      continue
    fi
    if "$_pp_candidate" -c "import sys; floor = tuple(int(part) for part in '$_pp_floor'.split('.')); raise SystemExit(0 if sys.version_info >= floor else 1)"; then
      printf -v "$1" '%s' "$_pp_candidate"
      return 0
    fi
  done
  return 1
}

python_probe::require_to() {
  local _pp_engine="$2"

  local _pp_floor
  _pp_floor="$(sed -n 's/^MIN_PYTHON = (\([0-9]*\), \([0-9]*\)).*/\1.\2/p' "$_pp_engine")"
  if [[ -z "$_pp_floor" ]]; then
    echo "FAIL: could not parse MIN_PYTHON from $_pp_engine" >&2
    exit 1
  fi

  if python_probe::find_to "$1" "$_pp_floor"; then
    return 0
  fi

  echo "SKIP: Python ${_pp_floor}+ not found" >&2
  exit 0
}

python_probe::require_repo_python3() {
  local _pp_gate="$1" _pp_floor _pp_found
  _pp_floor="$(sed -n 's/^requires-python = ">=\([0-9]*\.[0-9]*\)"$/\1/p' "${BASH_SOURCE[0]%/*}/../../pyproject.toml")"
  if [[ -z "$_pp_floor" ]]; then
    echo "$_pp_gate: cannot read requires-python in pyproject.toml. Fix: write it as requires-python = \">=3.N\". Removing it is not a fix." >&2
    exit 2
  fi
  if ! command -v python3 >/dev/null 2>&1; then
    _pp_found="is not on PATH"
  elif ! _pp_found="$(python3 -I -c "import sys; print('is Python %d.%d' % sys.version_info[:2]); floor = tuple(int(part) for part in '$_pp_floor'.split('.')); raise SystemExit(sys.version_info < floor)" 2>/dev/null)"; then
    _pp_found="${_pp_found:-does not run}"
  else
    return 0
  fi
  cat >&2 <<EOF
$_pp_gate: python3 $_pp_found. This check needs Python $_pp_floor or later (requires-python in pyproject.toml), so it checked nothing.
Fix: run \`bash scripts/setup-env.sh\`, then run this check again with .work/venv/bin first on PATH.
Not a fix: lowering requires-python, or skipping this check.
EOF
  exit 2
}
