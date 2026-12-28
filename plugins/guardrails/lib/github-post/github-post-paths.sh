# shellcheck shell=bash
# shellcheck disable=SC2154 # false-positive: the sourcing guard sets GHPOST_COMMAND; github-post-body.sh sets GHPOST_BODY_*

[[ -n "${_GUARDRAILS_GHPOST_PATHS_LOADED:-}" ]] && return 0
_GUARDRAILS_GHPOST_PATHS_LOADED=1

_GHPOST_PATHS_JQ="${BASH_SOURCE[0]%/*}/github-post-paths.jq"

ghpost::_read_paths() {
  local kind key text sh=""
  local -a to=()
  ((${GHPOST_PATHS_READ:-0})) && return 0
  GHPOST_PATHS_READ=1
  GHPOST_CODE=() GHPOST_SHOWN=()
  [[ "$GHPOST_COMMAND" == *$'\x01'* || "$GHPOST_COMMAND" == *$'\x1e'* || "$GHPOST_COMMAND" == *$'\x1f'* ]] && return 0
  [[ "$GHPOST_TOOL" != PowerShell ]] && hook::_bps_find_shfmt && sh=$(hash -t shfmt) || return 0
  command -v timeout >/dev/null 2>&1 && to=(timeout "${HOOK_BPS_TIMEOUT:-5}")
  while IFS=$'\x1f' read -r -d $'\x1e' kind key text; do
    case "$kind" in
      H)
        [[ "$key" =~ ^[0-9]+$ ]] || continue
        GHPOST_CODE[key]="$text"
        ;;
      S) GHPOST_SHOWN+=("$key") ;;
      *) ;;
    esac
  done < <(printf '%s' "$GHPOST_COMMAND" | ${to[@]+"${to[@]}"} "$sh" -ln bash --to-json 2>/dev/null |
    ${to[@]+"${to[@]}"} jq -j --arg command "$GHPOST_COMMAND" --arg short_values "$_GHPOST_SHORT_VALUES" --arg long_values "$_GHPOST_LONG_VALUE_RE" -f "$_GHPOST_PATHS_JQ" 2>/dev/null)
}

ghpost::only_shown() {
  local f n=0
  ghpost::_read_paths
  for f in ${GHPOST_SHOWN[@]+"${GHPOST_SHOWN[@]}"}; do [[ "$f" == "$1" ]] && n=$((n + 1)); done
  ((n)) || return 1
  for f in ${GHPOST_BODY_SRC[@]+"${GHPOST_BODY_SRC[@]}"}; do [[ "$f" == "$1" ]] && n=$((n - 1)); done
  ((n >= 0))
}

ghpost::code_to() {
  local -n __ghp_code="$1"
  ghpost::_read_paths
  local start="${HOOK_HEREDOC_BODIES[$2]%% *}"
  [[ -n "${GHPOST_CODE[start]+x}" ]] || return 1
  __ghp_code="${GHPOST_CODE[start]}"
}
