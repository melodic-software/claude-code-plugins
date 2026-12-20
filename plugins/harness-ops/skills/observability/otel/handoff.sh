# shellcheck shell=bash

obs_now_ms() {
  local ms
  ms="$(date +%s%3N 2>/dev/null || true)"
  if [[ "$ms" =~ ^[0-9]+$ ]]; then
    printf '%s\n' "$ms"
  else
    printf '%s000\n' "$(date +%s)"
  fi
}

OBS_START_MS="$(obs_now_ms)"

obs_json_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/\\t}"
  s="${s//$'\n'/\\n}"
  s="${s//$'\r'/}"
  printf '%s' "$s"
}

obs_repo_identity() {
  local dir="$1" url abs
  url="$(git -C "$dir" remote get-url origin 2>/dev/null | tr -d '\r' || true)"
  url="${url%.git}"
  if [[ "$url" =~ ^(https?|ssh)://[^/]+/(.+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[2]}"
  elif [[ "$url" =~ ^[^@/]+@[^:]+:(.+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  elif [[ -n "$url" ]]; then
    printf '%s\n' "$url"
  else
    abs="$(cd "$dir" 2>/dev/null && pwd -P)"
    printf '%s\n' "${abs:-$dir}"
  fi
}

obs_resolve_repo_path() {
  local repo_dir="$1" p="$2"
  if [[ -z "$repo_dir" || "$p" == /* || "$p" =~ ^[A-Za-z]: ]]; then
    printf '%s\n' "$p"
  else
    printf '%s/%s\n' "${repo_dir%/}" "$p"
  fi
}

obs_handoff_gap() {
  printf '{"code":"%s","surface":"%s","detail":"%s"}' \
    "$1" "$(obs_json_escape "$2")" "$(obs_json_escape "$3")"
}

obs_csv_append() {
  local var_name="$1" item="$2"
  if [[ -n "${!var_name}" ]]; then
    printf -v "$var_name" '%s,%s' "${!var_name}" "$item"
  else
    printf -v "$var_name" '%s' "$item"
  fi
}

obs_handoff_envelope() {
  local script_rel="$1" repo_id="$2" candidates_csv="$3" gaps_csv="$4" status="$5" elapsed
  elapsed=$(($(obs_now_ms) - OBS_START_MS))
  ((elapsed >= 0)) || elapsed=0
  printf '{"schema_version":"candidate-handoff/v1","producer":{"plugin":"harness-ops","skill":"observability","script":"%s"},"repo":"%s","status":"%s","elapsed_ms":%s,"candidates":[%s],"gaps":[%s]}\n' \
    "$script_rel" "$(obs_json_escape "$repo_id")" "$status" "$elapsed" "$candidates_csv" "$gaps_csv"
}
