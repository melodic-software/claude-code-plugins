# GENERATED from lib/hook-output.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

[[ -n "${_HOOK_UTILS_LOADED:-}" || -n "${_HOOK_OUTPUT_LOADED:-}" ]] && return 0
readonly _HOOK_OUTPUT_LOADED=1

if ! declare -F hook::json_escape_to >/dev/null 2>&1; then
  # shellcheck source=hook-json.sh
  source "${BASH_SOURCE[0]%/*}/hook-json.sh"
fi
if ! declare -F hook::telemetry_enabled >/dev/null 2>&1; then
  # shellcheck source=hook-telemetry.sh
  source "${BASH_SOURCE[0]%/*}/hook-telemetry.sh"
fi

hook::is_enabled() {
  local var_name="CLAUDE_PLUGIN_OPTION_${1}_ENABLED"
  [[ "${!var_name:-true}" == "true" ]]
}

hook::check_enabled() {
  hook::is_enabled "$1" || exit 0
}

hook::emit_channels() {
  local event="$1" ctx="$2" sysmsg="$3"
  [[ -n "$ctx" || -n "$sysmsg" ]] || return 0
  local __hu_ee __hu_ec __hu_es out="{"
  if [[ -n "$ctx" ]]; then
    hook::json_escape_to __hu_ee "$event"
    hook::json_escape_to __hu_ec "$ctx"
    out+='"hookSpecificOutput":{"hookEventName":"'"$__hu_ee"'","additionalContext":"'"$__hu_ec"'"}'
    [[ -n "$sysmsg" ]] && out+=","
  fi
  if [[ -n "$sysmsg" ]]; then
    hook::json_escape_to __hu_es "$sysmsg"
    out+='"systemMessage":"'"$__hu_es"'"'
  fi
  out+="}"
  hook::emit_document "$out"
}

hook::emit_document() {
  printf '%s\n' "$1"
}

hook::emit_skip_notice() {
  local event="$1" model="$2" user="${3-$2}" probe=$'\nPATH probed: ' path=""
  if [[ "$model" == *"$probe"* ]]; then
    path="${model#*"$probe"}"
    model="${model%%"$probe"*}"
  fi
  if [[ "$user" == *"$probe"* ]]; then
    path="${user#*"$probe"}"
    user="${user%%"$probe"*}"
  fi
  [[ -n "$path" ]] && printf 'PATH probed: %s\n' "$path" >&2
  [[ "${HOOK_NOTICE_TO_MODEL:-1}" == 1 ]] || model=""
  [[ "${HOOK_NOTICE_TO_USER:-1}" == 1 ]] || user=""
  HOOK_NOTICE_TO_MODEL=1
  HOOK_NOTICE_TO_USER=1
  hook::emit_channels "$event" "$model" "$user"
}

hook::stdin_cut_short_notice() {
  local msg="$2: hook stdin was cut short, so this tool call ran unchecked. If it recurs, the host is starved; see the stdin_read_timeout option."
  echo "$msg" >&2
  hook::emit_channels "" "" "$msg"
}

# systemMessage-only variant for a hook with nothing for the model. Notification
# hooks do not use it, per https://code.claude.com/docs/en/hooks#notification.
hook::emit_system_message() {
  hook::emit_channels "" "" "$1"
}

hook::session_agent_to() {
  local __hu_sa_s="no-session" __hu_sa_a="no-agent"
  if [[ "$3" =~ \"session_id\"[[:space:]]*:[[:space:]]*\"([^\"]+)\" ]]; then
    __hu_sa_s="${BASH_REMATCH[1]//[^A-Za-z0-9_-]/-}"
  fi
  if [[ "$3" =~ \"agent_id\"[[:space:]]*:[[:space:]]*\"([^\"]+)\" ]]; then
    __hu_sa_a="${BASH_REMATCH[1]}"
  elif [[ "$3" =~ \"transcript_path\"[[:space:]]*:[[:space:]]*\"(([^\"\\]|\\.)*)\" ]]; then
    __hu_sa_a="${BASH_REMATCH[1]##*/}"
    __hu_sa_a="${__hu_sa_a%.jsonl}"
  fi
  __hu_sa_a="${__hu_sa_a//[^A-Za-z0-9_-]/-}"
  printf -v "$1" '%s' "$__hu_sa_s"
  printf -v "$2" '%s' "${__hu_sa_a:-no-agent}"
}

hook::_state_dir_to() {
  [[ -n "${CLAUDE_PLUGIN_DATA:-}" ]] || return 1
  local __hu_sd="${CLAUDE_PLUGIN_DATA%/}/$2"
  if [[ ! -d "$__hu_sd" ]]; then
    mkdir -p "$__hu_sd" 2>/dev/null || return 1
  fi
  local __hu_sd_var="_HOOK_PRUNED_${2//[^A-Za-z0-9_]/_}"
  if [[ -z "${!__hu_sd_var:-}" ]]; then
    find "$__hu_sd" -maxdepth 1 -type f -mtime +7 -delete 2>/dev/null || true
    printf -v "$__hu_sd_var" '%s' 1
  fi
  printf -v "$1" '%s' "$__hu_sd"
}

hook::_file_key_to() {
  local __hu_fk="${2//[^A-Za-z0-9._-]/_}"
  ((${#__hu_fk} > 120)) && __hu_fk="${__hu_fk: -120}"
  printf -v "$1" '%s' "$__hu_fk"
}

hook::_claim() {
  (set -C && : >"$1") 2>/dev/null && return 0
  [[ -e "$1" ]] && return 1
  return 2
}

HOOK_NOTICE_TO_MODEL=1
HOOK_NOTICE_TO_USER=1
HOOK_NOTICE_KIND=full

# shellcheck disable=SC2034 # HOOK_NOTICE_KIND is read by callers, not here
hook::notice_once() {
  local key="$1" session agent dir
  HOOK_NOTICE_TO_MODEL=1
  HOOK_NOTICE_TO_USER=1
  HOOK_NOTICE_KIND=full
  hook::session_agent_to session agent "${2:-}"
  hook::_state_dir_to dir skip-notices || return 0
  local model="$dir/${key}.${session}.${agent}" user="$dir/${key}.${session}.user"
  hook::_claim "$model"
  case $? in 1) HOOK_NOTICE_TO_MODEL=0 ;; 2) return 0 ;; *) ;; esac
  hook::_claim "$user"
  case $? in 1) HOOK_NOTICE_TO_USER=0 ;; 2) return 0 ;; *) ;; esac
  if [[ "$HOOK_NOTICE_TO_USER" == 1 ]]; then
    return 0
  elif [[ "$HOOK_NOTICE_TO_MODEL" == 1 ]]; then
    HOOK_NOTICE_KIND=model
    return 0
  fi
  HOOK_NOTICE_KIND=silent
  HOOK_NOTICE_TO_MODEL=1
  HOOK_NOTICE_TO_USER=1
  return 1
}

hook::once_per_file() {
  local session agent dir fkey prev=""
  hook::session_agent_to session agent "$2"
  hook::_state_dir_to dir skip-notices || return 0
  hook::_file_key_to fkey "$3"
  local marker="$dir/${1}.${session}.${agent}.f.${fkey}"
  if [[ -f "$marker" ]]; then
    IFS= read -r prev <"$marker" || true
    [[ "$prev" == "$3" ]] && return 1
  fi
  printf '%s\n' "$3" 2>/dev/null >"$marker" || true
  return 0
}

hook::require() {
  command -v "$1" >/dev/null 2>&1 && return 0
  local model user
  if hook::prereq_notice_to model user "$1" "${4:-}" --label "$3" --no-path; then
    hook::emit_skip_notice "$2" "$model" "$user"
  fi
  exit 0
}

hook::prereq_notice_to() {
  local __hu_prn_m="$1" __hu_prn_u="$2" __hu_prn_id="$3" __hu_prn_in="$4"
  local __hu_prn_label="" __hu_prn_where="" __hu_prn_inst="" __hu_prn_inst_set=0 __hu_prn_path=1
  shift 4
  while (($#)); do
    case "$1" in
      --label) __hu_prn_label="$2" ;;
      --where) __hu_prn_where="$2" ;;
      --install)
        __hu_prn_inst="$2"
        __hu_prn_inst_set=1
        ;;
      --no-path)
        __hu_prn_path=0
        shift
        continue
        ;;
      *) ;;
    esac
    shift 2 || break
  done
  local __hu_prn_d __hu_prn_i __hu_prn_c __hu_prn_local __hu_prn_name
  hook::prerequisite_fields_to __hu_prn_d __hu_prn_i __hu_prn_c "$__hu_prn_id" __hu_prn_local __hu_prn_name
  [[ -n "$__hu_prn_label" ]] || __hu_prn_label="$__hu_prn_name"
  printf -v "$__hu_prn_m" '%s' ""
  printf -v "$__hu_prn_u" '%s' ""
  hook::notice_once "${__hu_prn_label}-${__hu_prn_id}" "$__hu_prn_in" || return 1
  if [[ -z "$__hu_prn_where" ]]; then
    __hu_prn_where="not on the hook PATH${__hu_prn_local:+ or at $__hu_prn_local}"
  fi
  ((__hu_prn_inst_set)) || __hu_prn_inst="${__hu_prn_i:+Install ($__hu_prn_i).}"
  local __hu_prn_head="$__hu_prn_label: $__hu_prn_id $__hu_prn_where. $__hu_prn_d"
  local __hu_prn_tail="No further notice this session; diagnose with: node \"${CLAUDE_PLUGIN_ROOT:-}/lib/prerequisites.mjs\" check \"${CLAUDE_PLUGIN_ROOT:-}\""
  ((__hu_prn_path)) && printf 'PATH probed: %s\n' "${PATH:-<unset>}" >&2
  [[ "$HOOK_NOTICE_TO_MODEL" == 1 ]] && printf -v "$__hu_prn_m" '%s' "$__hu_prn_head $__hu_prn_tail"
  [[ "$HOOK_NOTICE_TO_USER" == 1 ]] &&
    printf -v "$__hu_prn_u" '%s' "$__hu_prn_head ${__hu_prn_inst:+$__hu_prn_inst }Hooks read Claude Code's PATH, not your shell profile. $__hu_prn_tail"
  return 0
}

hook::prerequisite_fields_to() {
  local __hu_d="The hook skips its work." __hu_i="" __hu_c="" __hu_l=""
  local __hu_root="${CLAUDE_PLUGIN_ROOT:-}" __hu_txt="" __hu_name="" __hu_m
  local __hu_s='[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)"'
  if [[ -r "$__hu_root/prerequisites.json" ]]; then
    __hu_txt=$(<"$__hu_root/prerequisites.json")
    if [[ "$__hu_txt" =~ \"id\"[[:space:]]*:[[:space:]]*\"$4\"(.*) ]]; then
      __hu_txt="${BASH_REMATCH[1]}"
      __hu_txt="${__hu_txt%%\"id\"[[:space:]]*:*}"
      [[ "$__hu_txt" =~ \"degrade\"$__hu_s ]] && __hu_d="${BASH_REMATCH[1]}"
      [[ "$__hu_txt" =~ \"check\"$__hu_s ]] && __hu_c="${BASH_REMATCH[1]}"
      if [[ "$__hu_txt" =~ \"install\"[[:space:]]*:[[:space:]]*\{([^}]*)\} ]]; then
        __hu_m="${BASH_REMATCH[1]}"
        while [[ "$__hu_m" =~ \"([^\"]+)\"$__hu_s(.*) ]]; do
          __hu_i+="${__hu_i:+; }${BASH_REMATCH[1]}: ${BASH_REMATCH[2]}"
          __hu_m="${BASH_REMATCH[4]}"
        done
      fi
      if [[ "$__hu_txt" =~ \"local_bin\"[[:space:]]*:[[:space:]]*\[([^]]*)\] ]]; then
        __hu_m="${BASH_REMATCH[1]}"
        while [[ "$__hu_m" =~ \"(([^\"\\]|\\.)*)\"(.*) ]]; do
          __hu_l+="${__hu_l:+ or }${BASH_REMATCH[1]}"
          __hu_m="${BASH_REMATCH[3]}"
        done
      fi
      __hu_d="${__hu_d//\\\"/\"}"
    fi
  fi
  if [[ -r "$__hu_root/.claude-plugin/plugin.json" ]] &&
    [[ "$(<"$__hu_root/.claude-plugin/plugin.json")" =~ \"name\"$__hu_s ]]; then
    __hu_name="${BASH_REMATCH[1]}"
  else
    __hu_name="${__hu_root%/}"
    __hu_name="${__hu_name##*/}"
    if [[ "$__hu_name" =~ ^[0-9] ]]; then
      __hu_name="${__hu_root%/*}"
      __hu_name="${__hu_name##*/}"
    fi
  fi
  __hu_name="${__hu_name:-plugin}"
  if [[ -z "$__hu_c" ]]; then
    __hu_c="/${__hu_name}:check"
    [[ -d "$__hu_root/skills/check-prerequisites" ]] && __hu_c+="-prerequisites"
  fi
  printf -v "$1" '%s' "$__hu_d"
  printf -v "$2" '%s' "$__hu_i"
  printf -v "$3" '%s' "$__hu_c"
  [[ -n "${5:-}" ]] && printf -v "$5" '%s' "$__hu_l"
  [[ -n "${6:-}" ]] && printf -v "$6" '%s' "$__hu_name"
  return 0
}

hook::require_jq_blocking() {
  command -v jq >/dev/null 2>&1 && return 0
  echo "BLOCKED: jq is not on PATH, so $1 cannot read the command and denies every Bash and PowerShell call. Ask the user to install jq (https://jqlang.org/download/)." >&2
  exit 2
}

_HOOK_CTX_BUFFER=""

hook::ctx_reset() {
  _HOOK_CTX_BUFFER=""
}

hook::ctx_append() {
  _HOOK_CTX_BUFFER+="$1"$'\n'
}

hook::ctx_take_to() {
  local __hu_ct_trimmed="${_HOOK_CTX_BUFFER%"${_HOOK_CTX_BUFFER##*[![:space:]]}"}"
  __hu_ct_trimmed="${__hu_ct_trimmed#"${__hu_ct_trimmed%%[![:space:]]*}"}"
  hook::ctx_reset
  printf -v "$1" '%s' "$__hu_ct_trimmed"
}

hook::ctx_flush() {
  local __hu_cf_trimmed=""
  hook::ctx_take_to __hu_cf_trimmed
  hook::emit_channels "$1" "$__hu_cf_trimmed" ""
}

hook::findings_encode_to() {
  local __hu_fe_json='[]'
  if [[ -n "$2" ]] && hook::telemetry_enabled; then
    __hu_fe_json=$(printf '%s' "$2" | jq -R . | jq -s . 2>/dev/null) ||
      __hu_fe_json='[]'
  fi
  printf -v "$1" '%s' "$__hu_fe_json"
}

hook::findings_to() {
  local __hu_ft_dest="$1" __hu_ft_ctx="$2" __hu_ft_out="$3" __hu_ft_fd=""
  local __hu_ft_max=0 __hu_ft_more="" __hu_ft_delta=0 __hu_ft_in="" __hu_ft_file=""
  shift 3
  if (($#)) && [[ "$1" != --* ]]; then
    __hu_ft_fd="$1"
    shift
  fi
  while (($#)); do
    case "$1" in
      --max)
        __hu_ft_max="$2"
        shift 2
        ;;
      --more)
        __hu_ft_more="$2"
        shift 2
        ;;
      --delta)
        __hu_ft_delta=1
        __hu_ft_in="$2"
        __hu_ft_file="$3"
        shift 3
        ;;
      *) shift ;;
    esac
  done
  [[ "$__hu_ft_max" =~ ^[0-9]+$ ]] || __hu_ft_max=0
  local __hu_ft_raw="" __hu_ft_line __hu_ft_n=0
  while IFS= read -r __hu_ft_line; do
    [[ -n "$__hu_ft_line" ]] || continue
    __hu_ft_n=$((__hu_ft_n + 1))
    __hu_ft_raw+="$__hu_ft_line"$'\n'
    ((__hu_ft_max == 0 || __hu_ft_n <= __hu_ft_max)) && __hu_ft_ctx+=$'\n'"  $__hu_ft_line"
  done <<<"$__hu_ft_out"
  if ((__hu_ft_max > 0 && __hu_ft_n > __hu_ft_max)); then
    __hu_ft_ctx+=$'\n'"  ... and $((__hu_ft_n - __hu_ft_max)) more${__hu_ft_more:+ ($__hu_ft_more)}"
  fi
  [[ -n "$__hu_ft_fd" ]] && hook::findings_encode_to "$__hu_ft_fd" "$__hu_ft_raw"
  if ((__hu_ft_delta)); then
    local __hu_ft_s __hu_ft_a __hu_ft_dir __hu_ft_key __hu_ft_prev=""
    ((__hu_ft_n)) || __hu_ft_ctx=""
    hook::session_agent_to __hu_ft_s __hu_ft_a "$__hu_ft_in"
    if hook::_state_dir_to __hu_ft_dir finding-digests; then
      hook::_file_key_to __hu_ft_key "$__hu_ft_file"
      local __hu_ft_rec="$__hu_ft_dir/${__hu_ft_s}.${__hu_ft_a}.${__hu_ft_key}"
      if ((__hu_ft_n == 0)); then
        [[ -f "$__hu_ft_rec" ]] && { rm -f "$__hu_ft_rec" 2>/dev/null || true; }
      else
        local __hu_ft_now="max=$__hu_ft_max"$'\n'"$__hu_ft_file"$'\n'"$__hu_ft_raw"
        [[ -f "$__hu_ft_rec" ]] && { IFS= read -r -d '' __hu_ft_prev <"$__hu_ft_rec" || true; }
        if [[ "$__hu_ft_prev" == "$__hu_ft_now" ]]; then
          __hu_ft_ctx=""
        else
          printf '%s' "$__hu_ft_now" 2>/dev/null >"$__hu_ft_rec" || true
        fi
      fi
    fi
  fi
  printf -v "$__hu_ft_dest" '%s' "$__hu_ft_ctx"
  return 0
}

hook::findings_digest_reset() {
  [[ "$1" =~ \"source\"[[:space:]]*:[[:space:]]*\"(compact|clear)\" ]] || return 0
  local __hu_fr_s __hu_fr_a
  hook::session_agent_to __hu_fr_s __hu_fr_a "$1"
  [[ -n "${CLAUDE_PLUGIN_DATA:-}" ]] || return 0
  local __hu_fr_recs=("${CLAUDE_PLUGIN_DATA%/}/finding-digests/${__hu_fr_s}".*)
  [[ -e "${__hu_fr_recs[0]}" ]] && { rm -f "${__hu_fr_recs[@]}" 2>/dev/null || true; }
  return 0
}

hook::tool_missing_notice_to() {
  printf 'PATH probed: %s\n' "${PATH:-<unset>}" >&2
  printf -v "$1" '%s' "$2 (the probe re-runs on every $3 edit; this notice does not repeat this session). Hooks read Claude Code's PATH, not your shell profile${4:-}"
}
