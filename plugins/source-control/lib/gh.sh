# shellcheck shell=bash
if [[ -n "${SOURCE_CONTROL_GH:-}" ]] && ! type -P "$SOURCE_CONTROL_GH" >/dev/null 2>&1; then
  printf 'source-control: SOURCE_CONTROL_GH=%s is not an executable command; using gh\n' "$SOURCE_CONTROL_GH" >&2
  SOURCE_CONTROL_GH=gh
fi
gh() { command "${SOURCE_CONTROL_GH:-gh}" "$@"; }
