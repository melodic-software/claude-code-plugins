# shellcheck shell=bash
_source_control_gh_reads=''
_source_control_gh_cmd="${SOURCE_CONTROL_GH:-gh}"
if [[ "$_source_control_gh_cmd" == reads ]]; then
  _source_control_gh_cmd=gh
  _source_control_gh_reads="${BASH_SOURCE[0]%/*}"
  [[ "$_source_control_gh_reads" == "${BASH_SOURCE[0]}" ]] && _source_control_gh_reads=.
  _source_control_gh_reads="$(cd "$_source_control_gh_reads" 2>/dev/null && pwd)/gh-reads.sh"
  [[ -r "$_source_control_gh_reads" ]] || _source_control_gh_reads=''
fi
if [[ "$_source_control_gh_cmd" != gh ]] && ! type -P "$_source_control_gh_cmd" >/dev/null 2>&1; then
  printf 'source-control: SOURCE_CONTROL_GH=%s is not an executable command; using gh\n' "$_source_control_gh_cmd" >&2
  _source_control_gh_cmd=gh
fi
if [[ "$_source_control_gh_cmd" == */* && "$_source_control_gh_cmd" != /* ]]; then
  _source_control_gh_cmd="$PWD/$_source_control_gh_cmd"
fi
# One set for every PR event stream: reference/providers/github/pull-request/monitor.md
# shellcheck disable=SC2034 # read by the scripts that source this file
GH_PR_EVENT_TYPES="${SOURCE_CONTROL_PR_EVENT_TYPES:-com.github.pull_request.review.submitted.v1,com.github.pull_request.state.changed.v1,com.github.pull_request.head.changed.v1,com.github.pull_request.merge_conflict.v1,com.github.pull_request.check_suite.status.changed.v1}"
gh() {
  if [[ -n "$_source_control_gh_reads" ]]; then
    GHX_TAG="${GHX_TAG:-${0##*/}}" "$BASH" "$_source_control_gh_reads" "$@"
    return
  fi
  command "$_source_control_gh_cmd" "$@"
}
gh_present() { type -P "$_source_control_gh_cmd" >/dev/null 2>&1; }
gh_require() {
  gh_present && return 0
  local name="${0##*/}"
  printf '%s: %s not found on PATH\n' "${name%.sh}" "$_source_control_gh_cmd" >&2
  exit "${1:-5}"
}
