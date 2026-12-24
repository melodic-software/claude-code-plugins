# GENERATED from lib/hook-telemetry.sh by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
# shellcheck shell=bash

[[ -n "${_HOOK_UTILS_LOADED:-}" || -n "${_HOOK_TELEMETRY_LOADED:-}" ]] && return 0
readonly _HOOK_TELEMETRY_LOADED=1

if ! declare -F hook::json_compact_to >/dev/null 2>&1; then
  # shellcheck source=hook-json.sh
  source "${BASH_SOURCE[0]%/*}/hook-json.sh"
fi

hook::data_json_to() {
  local __hu_dj_dest="$1" __hu_dj_tool="$2" __hu_dj_file="$3" __hu_dj_changed="$4"
  shift 4
  local __hu_dj_stdin="{" __hu_dj_sep=""
  # shellcheck disable=SC2016  # jq program text: $tool and $file are jq's own variables
  local __hu_dj_prog='{tool:$tool,file:$file}'
  local __hu_dj_fallback='{"tool":"","file":""'
  local -a __hu_dj_args=(--arg tool "$__hu_dj_tool" --arg file "$__hu_dj_file"
    --arg changed "$__hu_dj_changed")
  local __hu_dj_key __hu_dj_kind __hu_dj_val
  while (($# >= 3)); do
    __hu_dj_key="$1"
    __hu_dj_kind="$2"
    __hu_dj_val="$3"
    shift 3
    case "$__hu_dj_kind" in
      array)
        __hu_dj_stdin+="${__hu_dj_sep}\"${__hu_dj_key}\":${__hu_dj_val:-[]}"
        __hu_dj_sep=","
        __hu_dj_prog+=" + {${__hu_dj_key}: .${__hu_dj_key}}"
        __hu_dj_fallback+=",\"${__hu_dj_key}\":[]"
        ;;
      *)
        __hu_dj_args+=(--arg "$__hu_dj_key" "$__hu_dj_val")
        __hu_dj_prog+=" + {${__hu_dj_key}: \$${__hu_dj_key}}"
        __hu_dj_fallback+=",\"${__hu_dj_key}\":\"\""
        ;;
    esac
  done
  __hu_dj_stdin+="}"
  __hu_dj_fallback+="}"
  # shellcheck disable=SC2016  # jq program text: $changed is jq's own variable
  __hu_dj_prog+=' + (if $changed == "" then {} else {changed: ($changed == "true")} end)'
  local __hu_dj_out=""
  __hu_dj_out=$(printf '%s' "$__hu_dj_stdin" |
    jq -c "${__hu_dj_args[@]}" "$__hu_dj_prog" 2>/dev/null) || __hu_dj_out=""
  __hu_dj_out="${__hu_dj_out//$'\r'/}"
  [[ -n "$__hu_dj_out" ]] || __hu_dj_out="$__hu_dj_fallback"
  printf -v "$__hu_dj_dest" '%s' "$__hu_dj_out"
}

hook::append_jsonl() {
  local file="$1" line="$2"
  if command -v flock >/dev/null 2>&1; then
    (
      flock -w 2 9 || exit 0
      printf '%s\n' "$line" >>"$file"
    ) 9>"${file}.lock" 2>/dev/null
  else
    printf '%s\n' "$line" >>"$file" 2>/dev/null
  fi
}

hook::telemetry_enabled() {
  [[ -n "${HOOK_TELEMETRY_SINK:-}" ]]
}

hook::emit_telemetry() {
  [[ -n "${HOOK_TELEMETRY_SINK:-}" ]] || return 0

  local hook_id="$1"
  local hook_event="$2"
  local status="$3"
  local start_epoch="$4"
  local data_json="$5"
  local repo_root="${6:-}"

  local now=${EPOCHREALTIME:-}
  [[ -n "$start_epoch" && -n "$now" ]] || return 0
  local s_s="${start_epoch%[.,]*}" s_f="${start_epoch#*[.,]}"
  local e_s="${now%[.,]*}" e_f="${now#*[.,]}"
  local duration_ms=$(((e_s * 1000000 + 10#$e_f - s_s * 1000000 - 10#$s_f) / 1000))

  local timestamp=""
  # printf %(fmt)T needs bash 4.2; older bash falls back to date:
  # https://tiswww.case.edu/php/chet/bash/NEWS
  TZ=UTC printf -v timestamp '%(%Y-%m-%dT%H:%M:%SZ)T' -1 2>/dev/null || timestamp=""
  [[ -n "$timestamp" ]] || timestamp=$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null) || timestamp=""

  local corr="" corr_key corr_payload="${HOOK_TELEMETRY_PAYLOAD-${INPUT-}}"
  if [[ -n "$corr_payload" ]]; then
    local corr_cut=':[[:space:]]*[[{]'
    local corr_t=""
    if ((${#corr_payload} <= 65536)); then
      corr_t=$corr_payload
      if [[ $corr_t == *\\* ]]; then
        corr_t=${corr_t//"\\\\"/@@}
        corr_t=${corr_t//"\\\""/@@}
      fi
    fi
    local corr_parts corr_i corr_n corr_depth=0 corr_root="" corr_seg
    local corr_o corr_c
    local corr_glob=0
    [[ $- == *f* ]] || corr_glob=1
    set -f
    local IFS='"'
    # shellcheck disable=SC2206 # false-positive: splitting on IFS='"' is the whole point
    corr_parts=($corr_t)
    ((corr_glob)) && set +f
    IFS=$' \t\n'
    corr_n=${#corr_parts[@]}
    if ((corr_n % 2 == 1 && corr_n > 1)); then
      for ((corr_i = 0; corr_i < corr_n; corr_i++)); do
        if ((corr_i % 2 == 0)); then
          corr_seg=${corr_parts[corr_i]}
          corr_root+=$corr_seg
          corr_o=${corr_seg//[\{\[]/}
          corr_c=${corr_seg//[\}\]]/}
          corr_depth=$((corr_depth + ${#corr_c} - ${#corr_o}))
        elif ((corr_depth == 1)); then
          corr_root+='"'${corr_parts[corr_i]}'"'
        fi
      done
    else
      corr_root=$corr_payload
      if [[ "$corr_root" =~ $corr_cut ]]; then
        corr_root=${corr_root%%"${BASH_REMATCH[0]}"*}
      fi
    fi
    for corr_key in session_id prompt_id tool_use_id agent_id; do
      if [[ "$corr_root" =~ \"$corr_key\"[[:space:]]*:[[:space:]]*\"([A-Za-z0-9._-]+)\" ]]; then
        corr+='"'"$corr_key"'":"'"${BASH_REMATCH[1]}"'",'
      fi
    done
  fi

  local envelope="" data="" data_trim="$data_json"
  while [[ "$data_trim" == *[$' \t\r\n'] ]]; do
    data_trim="${data_trim%?}"
  done
  if [[ "$data_trim" == \{*\} ]] && hook::json_compact_to data "$data_trim"; then
    local e_timestamp e_hook e_event e_status
    hook::json_escape_jq_to e_timestamp "$timestamp"
    hook::json_escape_jq_to e_hook "$hook_id"
    hook::json_escape_jq_to e_event "$hook_event"
    hook::json_escape_jq_to e_status "$status"
    envelope='{"schema_version":"1.1","timestamp":"'"$e_timestamp"'","hook":"'"$e_hook"'","hook_event":"'"$e_event"'","status":"'"$e_status"'","duration_ms":'"$duration_ms"','"$corr"'"data":'"$data"'}'
  else
    command -v jq >/dev/null 2>&1 || return 0
    local data_file envelope_rc=0
    # The data goes through a file: a Windows command line holds at most 32,767 characters:
    # https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-createprocessw
    data_file=$(mktemp) || return 0
    printf '%s' "$data_json" >"$data_file" && envelope=$(jq -nc \
      --arg schema_version "1.1" \
      --arg timestamp "$timestamp" \
      --arg hook "$hook_id" \
      --arg hook_event "$hook_event" \
      --arg status "$status" \
      --argjson duration_ms "$duration_ms" \
      --argjson corr "{${corr%,}}" \
      --slurpfile data "$data_file" \
      '{schema_version:$schema_version,timestamp:$timestamp,hook:$hook,hook_event:$hook_event,status:$status,duration_ms:$duration_ms} + $corr + {data:($data[0] // {})}' \
      2>/dev/null) || envelope_rc=1
    rm -f "$data_file"
    ((envelope_rc == 0)) || return 0
  fi

  local sink="$HOOK_TELEMETRY_SINK"
  case "$sink" in
    @*) return 0 ;;
    /* | [A-Za-z]:[/\\]*) ;;
    *)
      local root="${repo_root:-${CLAUDE_PROJECT_DIR:-}}"
      [[ -n "$root" ]] || return 0
      sink="${root%/}/$sink"
      ;;
  esac

  printf '%s\n' "$envelope" | ("$sink" >/dev/null 2>&1) &
}
