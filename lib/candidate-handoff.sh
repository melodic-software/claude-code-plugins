# shellcheck shell=bash

[[ -z "${_CANDIDATE_HANDOFF_LOADED:-}" ]] || return 0
_CANDIDATE_HANDOFF_LOADED=1

candidate_handoff_now_ms() {
  local ms
  ms="$(date +%s%3N 2>/dev/null || true)"
  if [[ "$ms" =~ ^[0-9]+$ ]]; then
    printf '%s\n' "$ms"
  else
    printf '%s000\n' "$(date +%s)"
  fi
}

CANDIDATE_HANDOFF_START_MS="$(candidate_handoff_now_ms)"

candidate_handoff_elapsed_ms() {
  local start="${1:-$CANDIDATE_HANDOFF_START_MS}" elapsed
  elapsed=$(($(candidate_handoff_now_ms) - start))
  ((elapsed >= 0)) || elapsed=0
  printf '%s\n' "$elapsed"
}

candidate_handoff_json_escape() {
  local s="$1" code oct hex ch
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  s="${s//$'\t'/\\t}"
  s="${s//$'\r'/\\r}"
  s="${s//$'\n'/\\n}"
  if [[ "$s" == *[[:cntrl:]]* ]]; then
    for ((code = 1; code <= 31; code++)); do
      case "$code" in
        9 | 10 | 13) continue ;;
        *) ;;
      esac
      printf -v oct '%03o' "$code"
      printf -v hex '%02x' "$code"
      printf -v ch '%b' "\\0$oct"
      s="${s//"$ch"/\\u00$hex}"
    done
  fi
  printf '%s' "$s"
}

candidate_handoff_json_str() {
  printf '"%s"' "$(candidate_handoff_json_escape "$1")"
}

candidate_handoff_repo_identity() {
  local dir="${1:-$PWD}" url abs
  url="$(git -c core.fsmonitor= -c core.hooksPath=/dev/null -C "$dir" remote get-url origin 2>/dev/null | tr -d '\r' || true)"
  url="${url%/}"
  url="${url%.git}"
  if [[ "$url" =~ ^[A-Za-z][A-Za-z0-9+.-]*://[^/]*/(.+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  elif [[ "$url" =~ ^[^@/]+@[^:/]+:(.+)$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  elif [[ -n "$url" && "$url" != *://* && "$url" != *@* ]]; then
    printf '%s\n' "$url"
  else
    abs="$(cd "$dir" 2>/dev/null && pwd -P || true)"
    printf '%s\n' "${abs:-$dir}"
  fi
}

candidate_handoff_gap() {
  printf '{"code":"%s","surface":"%s","detail":"%s"}' \
    "$(candidate_handoff_json_escape "$1")" \
    "$(candidate_handoff_json_escape "$2")" \
    "$(candidate_handoff_json_escape "$3")"
}

candidate_handoff_envelope() {
  local plugin="$1" skill="$2" script="$3" repo="$4" status="$5" candidates="${6:-}" gaps="${7:-}" elapsed="${8:-}"
  local producer payload
  [[ -n "$elapsed" ]] || elapsed="$(candidate_handoff_elapsed_ms)"
  producer="$(printf '{"plugin":"%s","skill":"%s"' \
    "$(candidate_handoff_json_escape "$plugin")" \
    "$(candidate_handoff_json_escape "$skill")")"
  if [[ -n "$script" ]]; then
    producer+="$(printf ',"script":"%s"}' "$(candidate_handoff_json_escape "$script")")"
  else
    producer+="}"
  fi
  payload="$(printf '{"schema_version":"candidate-handoff/v1","producer":%s,"repo":"%s","status":"%s","elapsed_ms":%s,"candidates":[%s],"gaps":[%s]}' \
    "$producer" \
    "$(candidate_handoff_json_escape "$repo")" \
    "$(candidate_handoff_json_escape "$status")" \
    "$elapsed" \
    "$candidates" \
    "$gaps")"
  if command -v iconv >/dev/null 2>&1; then
    printf '%s\n' "$payload" | iconv -f UTF-8 -t UTF-8 -c
  else
    printf '%s\n' "$payload"
  fi
}
