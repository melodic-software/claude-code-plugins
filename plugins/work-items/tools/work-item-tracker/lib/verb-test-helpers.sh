# shellcheck shell=bash
set -uo pipefail

# shellcheck source=plugins/work-items/tools/work-item-tracker/tests/lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../tests/lib.sh"

assert_help() {
  local script="$1" name out rc
  name="$(basename "$script")"
  out="$(bash "$script" --help 2>/dev/null)"
  rc=$?
  assert_eq "$name --help exit 0" "0" "$rc"
  if [[ -n "$out" ]]; then
    pass "$name --help non-empty stdout"
  else
    fail "$name --help non-empty stdout" "non-empty" "empty"
  fi
}

assert_usage_error() {
  local script="$1" name rc
  shift
  name="$(basename "$script")"
  bash "$script" "$@" >/dev/null 2>&1
  rc=$?
  assert_eq "$name usage error → exit 2" "2" "$rc"
}

copy_adapter_with_ceiling() {
  local src="$1" dest="$2" max="$3" program
  mkdir -p "$dest"
  cp "$src"/*.sh "$dest/"
  for program in "$src"/*.jq; do
    [[ ! -e "$program" ]] || cp "$program" "$dest/"
  done
  jq --argjson max "$max" '.limits.list_items_max = $max' "$src/capabilities.json" >"$dest/capabilities.json"
}
