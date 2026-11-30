# GENERATED from lib/gh.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash
_gh_seam_reads="${BASH_SOURCE[0]%/*}"
[[ "$_gh_seam_reads" == "${BASH_SOURCE[0]}" ]] && _gh_seam_reads=.
_gh_seam_reads="$(cd "$_gh_seam_reads" 2>/dev/null && pwd)/gh-reads.sh"
[[ -r "$_gh_seam_reads" ]] || _gh_seam_reads=''
_gh_seam_cmd="${GHX_READ_WRAPPER:-${SOURCE_CONTROL_GH:-}}"
if [[ -z "$_gh_seam_cmd" && -n "$_gh_seam_reads" ]]; then
  IFS=$'\t' read -r _ _gh_seam_cmd _ < <("$BASH" "$_gh_seam_reads" --config read_wrapper)
fi
_gh_seam_cmd="${_gh_seam_cmd:-gh}"
if [[ "$_gh_seam_cmd" == reads ]]; then
  _gh_seam_cmd=gh
else
  _gh_seam_reads=''
fi
if [[ "$_gh_seam_cmd" != gh ]] && ! type -P "$_gh_seam_cmd" >/dev/null 2>&1; then
  printf 'gh-reads: read_wrapper %s is not an executable command; using gh\n' "$_gh_seam_cmd" >&2
  _gh_seam_cmd=gh
fi
if [[ "$_gh_seam_cmd" == */* && "$_gh_seam_cmd" != /* ]]; then
  _gh_seam_cmd="$PWD/$_gh_seam_cmd"
fi
# One set for every PR event stream: reference/providers/github/pull-request/monitor.md
# shellcheck disable=SC2034 # read by the scripts that source this file
GH_PR_EVENT_TYPES="${SOURCE_CONTROL_PR_EVENT_TYPES:-com.github.pull_request.review.submitted.v1,com.github.pull_request.state.changed.v1,com.github.pull_request.head.changed.v1,com.github.pull_request.merge_conflict.v1,com.github.pull_request.check_suite.status.changed.v1}"
gh() {
  if [[ -n "$_gh_seam_reads" ]]; then
    GHX_TAG="${GHX_TAG:-${0##*/}}" "$BASH" "$_gh_seam_reads" "$@"
    return
  fi
  command "$_gh_seam_cmd" "$@"
}
gh_present() { type -P "$_gh_seam_cmd" >/dev/null 2>&1; }
gh_require() {
  gh_present && return 0
  local name="${0##*/}"
  printf '%s: %s not found on PATH\n' "${name%.sh}" "$_gh_seam_cmd" >&2
  exit "${1:-5}"
}
