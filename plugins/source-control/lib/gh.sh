# shellcheck shell=bash
_source_control_gh_reads=''
if [[ "${SOURCE_CONTROL_GH:-}" == reads ]]; then
  SOURCE_CONTROL_GH=gh
  _source_control_gh_reads="${BASH_SOURCE[0]%/*}"
  [[ "$_source_control_gh_reads" == "${BASH_SOURCE[0]}" ]] && _source_control_gh_reads=.
  _source_control_gh_reads="$(cd "$_source_control_gh_reads" 2>/dev/null && pwd)/gh-reads.sh"
  [[ -r "$_source_control_gh_reads" ]] || _source_control_gh_reads=''
fi
if [[ -n "${SOURCE_CONTROL_GH:-}" && "$SOURCE_CONTROL_GH" != gh ]] && ! type -P "$SOURCE_CONTROL_GH" >/dev/null 2>&1; then
  printf 'source-control: SOURCE_CONTROL_GH=%s is not an executable command; using gh\n' "$SOURCE_CONTROL_GH" >&2
  SOURCE_CONTROL_GH=gh
fi
if [[ "${SOURCE_CONTROL_GH:-}" == */* && "$SOURCE_CONTROL_GH" != /* ]]; then
  SOURCE_CONTROL_GH="$PWD/$SOURCE_CONTROL_GH"
fi
gh() {
  if [[ -n "$_source_control_gh_reads" ]]; then
    GHX_TAG="${GHX_TAG:-${0##*/}}" "$BASH" "$_source_control_gh_reads" "$@"
    return
  fi
  command "${SOURCE_CONTROL_GH:-gh}" "$@"
}
gh_present() { type -P "${SOURCE_CONTROL_GH:-gh}" >/dev/null 2>&1; }
gh_require() {
  gh_present && return 0
  local name="${0##*/}"
  printf '%s: %s not found on PATH\n' "${name%.sh}" "${SOURCE_CONTROL_GH:-gh}" >&2
  exit "${1:-5}"
}
