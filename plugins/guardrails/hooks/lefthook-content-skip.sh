# shellcheck shell=bash
# https://lefthook.dev/examples/lefthook-local/ and https://lefthook.dev/usage/envs/LEFTHOOK_EXCLUDE

[[ -n "${_GUARDRAILS_LEFTHOOK_CONTENT_SKIP_LOADED:-}" ]] && return 0
_GUARDRAILS_LEFTHOOK_CONTENT_SKIP_LOADED=1

LEFTHOOK_CONTENT_JOB_ERE='guardrails-remote-pre-(commit|push)-content'
LEFTHOOK_LOCAL_ERE='(^|[^[:alnum:]_-])\.?lefthook-local\.(ya?ml|jsonc?|toml)([^[:alnum:]_]|$)'
# shellcheck disable=SC2034  # read by block-no-verify.sh and block-lefthook-content-skip.sh
LEFTHOOK_CONTENT_SKIP_MSG="The guardrails content scans (guardrails-remote-pre-commit-content, guardrails-remote-pre-push-content) have no per-clone skip. Fix what the scan reports, or revert or fix the scan on main."

lefthook::flatten_to() {
  local -n _lf="$1"
  _lf="${2,,}"
  _lf="${_lf//[\'\"\`\\]/}"
}

lefthook::names_content_job() {
  local flat
  lefthook::flatten_to flat "$1"
  [[ "$flat" =~ $LEFTHOOK_CONTENT_JOB_ERE ]]
}

lefthook::is_local_config() {
  local p="${1//\\//}"
  [[ "${p##*/}" =~ ^\.?lefthook-local\.(ya?ml|jsonc?|toml)$ ]]
}

lefthook::command_skips_content() {
  local flat
  lefthook::flatten_to flat "$1"
  [[ "$flat" =~ $LEFTHOOK_CONTENT_JOB_ERE ]] || return 1
  [[ "$flat" == *lefthook_exclude* || "$flat" =~ $LEFTHOOK_LOCAL_ERE ]]
}
