# shellcheck shell=bash
if [[ -n "${SOURCE_CONTROL_GH:-}" ]] && ! type -P "$SOURCE_CONTROL_GH" >/dev/null 2>&1; then
  printf 'source-control: SOURCE_CONTROL_GH=%s is not an executable command; using gh\n' "$SOURCE_CONTROL_GH" >&2
  SOURCE_CONTROL_GH=gh
fi
if [[ "${SOURCE_CONTROL_GH:-}" == */* && "$SOURCE_CONTROL_GH" != /* ]]; then
  SOURCE_CONTROL_GH="$PWD/$SOURCE_CONTROL_GH"
fi
gh() { command "${SOURCE_CONTROL_GH:-gh}" "$@"; }
gh_present() { type -P "${SOURCE_CONTROL_GH:-gh}" >/dev/null 2>&1; }
gh_require() {
  gh_present && return 0
  local name="${0##*/}"
  printf '%s: %s not found on PATH\n' "${name%.sh}" "${SOURCE_CONTROL_GH:-gh}" >&2
  exit "${1:-5}"
}
