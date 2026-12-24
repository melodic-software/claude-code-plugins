# shellcheck shell=bash
# https://lefthook.dev/examples/lefthook-local/ and https://lefthook.dev/usage/envs/LEFTHOOK_EXCLUDE

[[ -n "${_GUARDRAILS_LEFTHOOK_CONTENT_SKIP_LOADED:-}" ]] && return 0
_GUARDRAILS_LEFTHOOK_CONTENT_SKIP_LOADED=1

LEFTHOOK_CONTENT_JOBS=(
  standards-pre-commit-content
  standards-pre-push-content
  standards-pre-push-identity
  standards-gitleaks
  standards-lint
  standards-pipeline
  standards-zizmor
  guardrails-remote-pre-commit-content
  guardrails-remote-pre-push-content
)
LEFTHOOK_CONTENT_TAGS=(actions commit-identity content-scan gitleaks guardrails lint security zizmor)

printf -v _LF_JOBS '|%s' "${LEFTHOOK_CONTENT_JOBS[@]}"
_LF_JOBS="${_LF_JOBS#|}"
LEFTHOOK_CONTENT_JOB_ERE="($_LF_JOBS)([^[:alnum:]_-]|$)"
printf -v _LF_TAGS '|%s' "${LEFTHOOK_CONTENT_TAGS[@]}"
_LF_TAGS="${_LF_TAGS#|}"

_LF_EXCLUDE_ASSIGN="(env:)?lefthook_exclude['\"]?[]})]*[[:space:]]*[+]?="
_LF_EXCLUDE_ENTRY="lefthook_exclude['\"][[:space:]]*[,:]"
_LF_EXCLUDE_ITEM="(env:/?|setx[[:space:]]+)lefthook_exclude['\"]?([[:space:]]+-[a-z]+)*[[:space:]:]"
LEFTHOOK_EXCLUDE_SET_ERE="(['\"]|set[[:space:]]+)?($_LF_EXCLUDE_ASSIGN|$_LF_EXCLUDE_ENTRY|$_LF_EXCLUDE_ITEM)[[:space:]]*"
LEFTHOOK_EXCLUDE_VALUE_FIRST_ERE='-value[[:space:]:]+([^;|&]*)env:/?lefthook_exclude'
LEFTHOOK_WORD_ERE="^('[^']*'|\"[^\"]*\"|[^][:space:]'\";|&)}]+)*"
LEFTHOOK_VALUE_TAG_ERE="(^|,)[[:space:]]*($_LF_TAGS)[[:space:]]*(,|$)"

_LF_NODE_PROPERTIES='[[:space:]]*([&!][^[:space:]]*[[:space:]]*)*'
_LF_LIST_TAG="$_LF_NODE_PROPERTIES($_LF_TAGS)([^[:alnum:]_-]|$)"
_LF_LIST_INLINE="[]})[:space:]]*(:|[+|]?=|\\.[a-z]+\\()[[:space:].+(]*$_LF_NODE_PROPERTIES(\\[([^]]*[[:space:],])?)?$_LF_LIST_TAG"
_LF_LIST_START="([[:space:]]*:$_LF_NODE_PROPERTIES|[^/"$'\n'"]*/[[:space:]]*[ai])"
_LF_LIST_ITEMS="$_LF_LIST_START([[:space:]]*(#|-[[:space:]])[^"$'\n'"]*"$'\n'")*[[:space:]]*-[[:space:]]+$_LF_LIST_TAG"
LEFTHOOK_CONFIG_TAG_ERE="exclude_tags($_LF_LIST_INLINE|$_LF_LIST_ITEMS)"

_LF_SCAN_HOOK='(pre-commit|pre-push)'
_LF_SKIP_KEY='(skip|only)'
LEFTHOOK_HOOK_BLOCK_ERE="(^|[^[:alnum:]_.-])${_LF_SCAN_HOOK}[[:space:]]*(:|\\])$_LF_NODE_PROPERTIES(#.*)?$"
LEFTHOOK_HOOK_BRACE_ERE="(^|[^[:alnum:]_.-])${_LF_SCAN_HOOK}[[:space:]]*[:=]$_LF_NODE_PROPERTIES"
LEFTHOOK_HOOK_PATH_ERE="$_LF_SCAN_HOOK\\]?[.[]+$_LF_SKIP_KEY\\]?[[:space:]]*[+|]?[:=][[:space:]]*([^=[:space:],})]+)"
LEFTHOOK_SKIP_ENTRY_ERE="(^|[,[:space:]])${_LF_SKIP_KEY}[[:space:]]*[:=][[:space:]]*([^[:space:],#]*)"

LEFTHOOK_LOCAL_ERE='(^|[^[:alnum:]_-])\.?lefthook-local\.(ya?ml|jsonc?|toml)([^[:alnum:]_]|$)'

# shellcheck disable=SC2034 # false-positive: read by block-no-verify.sh and block-lefthook-content-skip.sh
LEFTHOOK_CONTENT_SKIP_MSG="The content scans ${_LF_JOBS//|/, } look for secrets, machine paths and a wrong commit identity, so no clone may skip them by job name, by tag (${_LF_TAGS//|/, }) or by skipping all of pre-commit or pre-push. Fix: keep every such entry out of LEFTHOOK_EXCLUDE and lefthook-local, remove the ones that are there in one edit, and fix what the scan reports. If the command only mentions a scan job, as a search or a commit message does, run that part in a separate call that does not hold LEFTHOOK_EXCLUDE or lefthook-local. If the scan itself is broken, fix or revert it on main. Not a fix: skipping the hook another way."

lefthook::flatten_to() {
  local -n _lf="$1"
  _lf="${2,,}"
  _lf="${_lf//[\'\"\`\\]/}"
}

lefthook::holds_skip_entry() {
  local rest="$1"
  while [[ "$rest" =~ $LEFTHOOK_SKIP_ENTRY_ERE ]]; do
    [[ "${BASH_REMATCH[2]}=${BASH_REMATCH[3]}" == @(skip=false|only=true) ]] || return 0
    rest="${rest#*"${BASH_REMATCH[0]}"}"
  done
  return 1
}

lefthook::skips_scan_hook() {
  local text="$1" line lead body hook_lead="" child_lead="" in_block="" group
  [[ "$text" =~ $_LF_SCAN_HOOK && "$text" =~ $_LF_SKIP_KEY ]] || return 1
  body="$text"
  while [[ "$body" =~ $LEFTHOOK_HOOK_PATH_ERE ]]; do
    body="${body#*"${BASH_REMATCH[0]}"}"
    lefthook::holds_skip_entry "${BASH_REMATCH[2]}=${BASH_REMATCH[3]}" && return 0
  done
  while IFS= read -r line; do
    [[ "$line" =~ ^([[:space:]]*)([^[:space:]#].*)$ ]] || continue
    lead="${BASH_REMATCH[1]}" body="${BASH_REMATCH[2]}"
    if [[ "$body" =~ $LEFTHOOK_HOOK_BLOCK_ERE ]]; then
      in_block="${BASH_REMATCH[3]}" hook_lead="$lead" child_lead=""
      continue
    fi
    case "$in_block" in
      :) ((${#lead} > ${#hook_lead})) || in_block="" ;;
      ']') [[ "$body" != '['* ]] || in_block="" ;;
      *) ;;
    esac
    [[ -n "$in_block" ]] || continue
    [[ -n "$child_lead" ]] || child_lead="$lead"
    [[ "$lead" == "$child_lead" && "$body" =~ ^(skip|only)[[:space:]:=] ]] && lefthook::holds_skip_entry "$body" && return 0
  done <<<"$text"
  [[ "$text" =~ $LEFTHOOK_HOOK_BRACE_ERE\{ ]] || return 1
  while [[ "$text" =~ [\[{]([^][{}]*)[]}] ]]; do
    group="${BASH_REMATCH[0]}" body="${BASH_REMATCH[1]}"
    [[ "$group" == '{'* && "${text%%"$group"*}" =~ $LEFTHOOK_HOOK_BRACE_ERE$ ]] && lefthook::holds_skip_entry "$body" && return 0
    text=${text/"$group"/_}
  done
  return 1
}

lefthook::value_names_content_tag() {
  [[ "$1" =~ $LEFTHOOK_WORD_ERE ]]
  [[ "${BASH_REMATCH[0]//[\'\"]/}" =~ $LEFTHOOK_VALUE_TAG_ERE ]]
}

lefthook::sets_content_tag() {
  local rest="${1//\\$'\n'/}" wrapped
  rest="${rest//\\ /_}"
  rest="${rest,,}"
  rest="${rest//[\\\`]/}"
  rest="${rest//\$\'/\'}"
  [[ "$rest" =~ $LEFTHOOK_EXCLUDE_VALUE_FIRST_ERE ]] &&
    lefthook::value_names_content_tag "${BASH_REMATCH[1]}" && return 0
  while [[ "$rest" =~ $LEFTHOOK_EXCLUDE_SET_ERE ]]; do
    wrapped="${BASH_REMATCH[1]}"
    rest="${rest#*"${BASH_REMATCH[0]}"}"
    lefthook::value_names_content_tag "$rest" && return 0
    [[ -n "$wrapped" && "${rest%%[\'\"\;|&]*}" =~ $LEFTHOOK_VALUE_TAG_ERE ]] && return 0
  done
  return 1
}

lefthook::config_skips_content() {
  local text="${1//\\n/$'\n'}" flat
  text="${text//\`n/$'\n'}"
  lefthook::flatten_to flat "${text//[\'\"] [\'\"]/$'\n'}"
  LEFTHOOK_CONTENT_FOUND=""
  if [[ "$flat" =~ $LEFTHOOK_CONTENT_JOB_ERE ]]; then
    LEFTHOOK_CONTENT_FOUND="the job name ${BASH_REMATCH[1]}"
  elif [[ "$flat" =~ $LEFTHOOK_CONFIG_TAG_ERE && "${BASH_REMATCH[0]}" =~ ($_LF_TAGS)[^[:alnum:]_-]?$ ]]; then
    LEFTHOOK_CONTENT_FOUND="the tag ${BASH_REMATCH[1]} in exclude_tags"
  elif lefthook::skips_scan_hook "$flat"; then
    LEFTHOOK_CONTENT_FOUND="a skip or only setting on all of pre-commit or pre-push"
  fi
  [[ -n "$LEFTHOOK_CONTENT_FOUND" ]]
}

lefthook::is_local_config() {
  local p="${1//\\//}"
  [[ "${p##*/}" =~ ^\.?lefthook-local\.(ya?ml|jsonc?|toml)$ ]]
}

lefthook::command_skips_content() {
  local flat
  lefthook::flatten_to flat "$1"
  if [[ "$flat" == *lefthook_exclude* ]]; then
    [[ "$flat" =~ $LEFTHOOK_CONTENT_JOB_ERE ]] && return 0
    lefthook::sets_content_tag "$1" && return 0
  fi
  [[ "$flat" =~ $LEFTHOOK_LOCAL_ERE ]] && lefthook::config_skips_content "$1"
}
