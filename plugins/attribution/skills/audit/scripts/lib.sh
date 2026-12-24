# shellcheck shell=bash

_CFG_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_CFG_LIB="${_CFG_LIB%/*/*/*}/lib"

# shellcheck source=plugins/attribution/lib/config-root.sh
source "$_CFG_LIB/config-root.sh"
# shellcheck source=plugins/attribution/lib/opt-value.sh
source "$_CFG_LIB/opt-value.sh"

json_str_to() {
  local -n _js_dest="$1"
  local _js="$2" _js_code _js_hex _js_char
  _js="${_js//\\/\\\\}"
  _js="${_js//\"/\\\"}"
  _js="${_js//$'\t'/\\t}"
  _js="${_js//$'\r'/\\r}"
  _js="${_js//$'\n'/\\n}"
  if [[ "$_js" == *[[:cntrl:]]* ]]; then
    for _js_code in {1..31}; do
      printf -v _js_hex '%02x' "$_js_code"
      printf -v _js_char '%b' "\\x$_js_hex"
      _js="${_js//"$_js_char"/\\u00$_js_hex}"
    done
  fi
  _js_dest="\"$_js\""
}

json_str() {
  local quoted
  json_str_to quoted "$1"
  printf '%s' "$quoted"
}

dir_of() {
  local p="$1"
  while [[ "$p" == */ && "$p" != / ]]; do p="${p%/}"; done
  if [[ "$p" != */* ]]; then
    REPLY="."
    return
  fi
  p="${p%/*}"
  while [[ "$p" == */ ]]; do p="${p%/}"; done
  REPLY="${p:-/}"
}

CFG_USER_CONFIG_KEYS=(budgets.searches_per_candidate budgets.fetches_per_candidate
  budgets.corpus_fetch_ceiling judge_samples accuracy.nomination_passes
  accuracy.judge_lens_diversity accuracy.review_agents accuracy.deep_research_on_exhaustion)
declare -A CFG_USER_CONFIG=()

cfg_user_config() {
  local key="${1%%=*}" value="${1#*=}" known
  [[ "$1" == *=* ]] || return 1
  for known in "${CFG_USER_CONFIG_KEYS[@]}"; do
    [[ "$key" == "$known" ]] || continue
    [[ -z "$value" || "$value" == *"\${user_config."* ]] || CFG_USER_CONFIG["$key"]="$value"
    return 0
  done
  return 1
}

cfg_layers_init() {
  local config_root="$1" home="docs/conventions" resolved name
  CFG_LAYERS=()
  [[ "${#CFG_USER_CONFIG[@]}" -eq 0 ]] || CFG_LAYERS+=(userConfig)
  if [[ "$(config_root_classify "$config_root")" == repo ]]; then
    if resolved="$(bash "$_CFG_LIB/resolve-convention-home.sh" --root "$config_root" 2>/dev/null)" && [[ -n "$resolved" ]]; then
      home="$resolved"
    fi
    for name in attribution attribution.local; do
      cfg_layer_add "$config_root/$home/$name.yaml"
    done
  fi
}

cfg_layer_add() {
  local path="$1" layer
  [[ -f "$path" ]] || return 0
  for layer in ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}; do
    [[ "$layer" != userConfig ]] || continue
    config_root_paths_same "$layer" "$path" && return 0
  done
  if ! bash "$_CFG_LIB/parse-concern-value.sh" --strict "$path" __probe__ >/dev/null 2>&1; then
    echo "attribution: $path does not parse (quote a value that starts with *, & or !); its settings are not read" >&2
    return 0
  fi
  CFG_LAYERS+=("$path")
}

CFG_SOURCE=""

cfg_scalar() {
  local -n _cfg_dest="$1"
  local _cfg_key="$2" _cfg_ere="${3:-}" _cfg_layer _cfg_v _cfg_out="${4:-}" _cfg_src=""
  for _cfg_layer in ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}; do
    if [[ "$_cfg_layer" == userConfig ]]; then
      _cfg_v="${CFG_USER_CONFIG[$_cfg_key]-}"
    else
      _cfg_v="$(bash "$_CFG_LIB/parse-concern-value.sh" --strict "$_cfg_layer" "$_cfg_key" 2>/dev/null)" || continue
    fi
    _cfg_v="${_cfg_v//$'\r'/}"
    [[ -n "$_cfg_v" ]] || continue
    [[ -z "$_cfg_ere" || "$_cfg_v" =~ $_cfg_ere ]] || continue
    _cfg_out="$_cfg_v"
    _cfg_src="$_cfg_layer"
  done
  CFG_SOURCE="$_cfg_src"
  _cfg_dest="$_cfg_out"
}

cfg_list() {
  local -n _cfg_arr="$1"
  local _cfg_key="$2" _cfg_layer _cfg_v _cfg_src="" _cfg_bom=$'\xEF\xBB\xBF'
  for _cfg_layer in ${CFG_LAYERS[@]+"${CFG_LAYERS[@]}"}; do
    [[ "$_cfg_layer" != userConfig ]] || continue
    grep -Eq "^(${_cfg_bom})?[\"']?${_cfg_key}[\"']?[[:space:]]*:" "$_cfg_layer" 2>/dev/null || continue
    _cfg_v="$(bash "$_CFG_LIB/parse-concern-value.sh" --strict --list "$_cfg_layer" "$_cfg_key" 2>/dev/null)" || continue
    _cfg_v="${_cfg_v//$'\r'/}"
    _cfg_src="$_cfg_layer"
    if [[ -n "${_cfg_v//[[:space:]]/}" ]]; then
      mapfile -t _cfg_arr <<<"$_cfg_v"
    else
      _cfg_arr=()
    fi
  done
  # shellcheck disable=SC2034 # outside-limit: only the sourcing script reads CFG_SOURCE
  CFG_SOURCE="$_cfg_src"
}

cfg_from_label() {
  if [[ -z "$1" ]]; then
    printf '(bundled default)'
  else
    printf '(from %s)' "$1"
  fi
}

cfg_layers_print() {
  local layer
  echo "Config layers (later refines earlier):"
  if [[ "${#CFG_LAYERS[@]}" -eq 0 ]]; then
    echo "  (none; bundled defaults)"
  else
    for layer in "${CFG_LAYERS[@]}"; do echo "  $layer"; done
  fi
}
