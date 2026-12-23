# shellcheck shell=bash
# https://lefthook.dev/examples/lefthook-local/ and https://lefthook.dev/usage/envs/LEFTHOOK_EXCLUDE

[[ -n "${_GUARDRAILS_LEFTHOOK_CONTENT_SKIP_LOADED:-}" ]] && return 0
_GUARDRAILS_LEFTHOOK_CONTENT_SKIP_LOADED=1

LEFTHOOK_CONTENT_JOBS=(
  standards-pre-commit-content
  standards-pre-push-content
  standards-gitleaks
  guardrails-remote-pre-commit-content
  guardrails-remote-pre-push-content
)
LEFTHOOK_CONTENT_TAGS=(content-scan gitleaks guardrails security)

printf -v _LF_JOBS '|%s' "${LEFTHOOK_CONTENT_JOBS[@]}"
_LF_JOBS="${_LF_JOBS#|}"
LEFTHOOK_CONTENT_JOB_ERE="($_LF_JOBS)"
printf -v _LF_TAGS '|%s' "${LEFTHOOK_CONTENT_TAGS[@]}"
_LF_TAGS="${_LF_TAGS#|}"
_LF_TAG="($_LF_TAGS)([^[:alnum:]_-]|$)"

_LF_ENV_LIST="([^[:space:],;|&]*[[:space:]]*,[[:space:]]*)*$_LF_TAG"
_LF_ENV_ASSIGN='lefthook_exclude\}?[[:space:]]*\+?=[[:space:]]*'
_LF_ENV_SET_ITEM='env:lefthook_exclude[[:space:]]+(-[a-z]+[[:space:]]+)*'
_LF_ENV_SET_METHOD='setenvironmentvariable\([[:space:]]*lefthook_exclude[[:space:]]*,[[:space:]]*'
LEFTHOOK_EXCLUDE_TAG_ERE="($_LF_ENV_ASSIGN|$_LF_ENV_SET_ITEM|$_LF_ENV_SET_METHOD)$_LF_ENV_LIST"
LEFTHOOK_EXCLUDE_TAG_ERE+="|-value[[:space:]]+${_LF_ENV_LIST}[^;|&]*env:lefthook_exclude"

_LF_LIST_INLINE="[[:space:]]*\\+?[:=][[:space:]]*(\\[([^]]*[[:space:],])?)?$_LF_TAG"
_LF_LIST_ITEMS="[[:space:]]*:([[:space:]]+(#[^"$'\n'"]*|-[[:space:]]+[^[:space:]]+))*[[:space:]]+-[[:space:]]+$_LF_TAG"
LEFTHOOK_CONFIG_TAG_ERE="exclude_tags($_LF_LIST_INLINE|$_LF_LIST_ITEMS)"

LEFTHOOK_LOCAL_ERE='(^|[^[:alnum:]_-])\.?lefthook-local\.(ya?ml|jsonc?|toml)([^[:alnum:]_]|$)'

# shellcheck disable=SC2034  # read by block-no-verify.sh and block-lefthook-content-skip.sh
LEFTHOOK_CONTENT_SKIP_MSG="The content scans ${_LF_JOBS//|/, } look for secrets and machine paths, so no clone may skip them by job name or by tag (${_LF_TAGS//|/, }). Fix: leave these names and tags out of LEFTHOOK_EXCLUDE and lefthook-local, and fix what the scan reports. If the scan itself is broken, fix or revert it on main. Not a fix: skipping the hook another way."

lefthook::flatten_to() {
  local -n _lf="$1"
  _lf="${2,,}"
  _lf="${_lf//[\'\"\`\\]/}"
}

lefthook::excludes_content_tag() {
  local text="${1//\\n/$'\n'}" flat
  lefthook::flatten_to flat "${text//\`n/$'\n'}"
  [[ "$flat" =~ $LEFTHOOK_CONFIG_TAG_ERE ]]
}

lefthook::names_content_job() {
  local flat
  lefthook::flatten_to flat "$1"
  [[ "$flat" =~ $LEFTHOOK_CONTENT_JOB_ERE ]] || lefthook::excludes_content_tag "$1"
}

lefthook::is_local_config() {
  local p="${1//\\//}"
  [[ "${p##*/}" =~ ^\.?lefthook-local\.(ya?ml|jsonc?|toml)$ ]]
}

lefthook::command_skips_content() {
  local flat
  lefthook::flatten_to flat "$1"
  [[ "$flat" == *lefthook_exclude* && "$flat" =~ $LEFTHOOK_CONTENT_JOB_ERE|$LEFTHOOK_EXCLUDE_TAG_ERE ]] && return 0
  [[ "$flat" =~ $LEFTHOOK_LOCAL_ERE ]] && lefthook::names_content_job "$1"
}
