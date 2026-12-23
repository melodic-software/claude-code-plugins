#!/usr/bin/env bash
port_status() {
  local port="$1" host="${2:-127.0.0.1}"
  if command -v curl >/dev/null 2>&1; then
    local rc=0 url_host="$host"
    [[ "$host" == *:* ]] && url_host="[$host]"
    curl --noproxy '*' -sS --max-time 2 -o /dev/null "http://${url_host}:${port}" 2>/dev/null || rc=$?
    case "$rc" in
      0 | 1 | 8 | 52 | 56) printf 'listening\n' ;;
      *) printf 'free\n' ;;
    esac
    return 0
  fi
  if (exec 3<>"/dev/tcp/${host}/${port}") 2>/dev/null; then
    exec 3>&- 3<&-
    printf 'listening\n'
    return 0
  fi
  printf 'free\n'
  return 0
}

_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/harness-ops/lib/managed-scope.sh
source "${_sd%/*/*/*}/lib/managed-scope.sh"
unset _sd

settings_files() {
  local project="${CLAUDE_PROJECT_DIR:-$PWD}" override="" dropin
  [[ -n "${NET_PROBE_MANAGED_DIR:-}" ]] && override="$NET_PROBE_MANAGED_DIR/managed-settings.json"
  dropin="$(mscope::dropin_dir "$override")"
  printf '%s\n' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json" \
    "$project/.claude/settings.json" "$project/.claude/settings.local.json" \
    "$(mscope::base_file "$override")"
  if [[ -d "$dropin" ]]; then
    find "$dropin" -maxdepth 1 -name '*.json' -print | LC_ALL=C sort
  fi
}

otel_setting() {
  local key="$1" file value found=""
  if command -v jq >/dev/null 2>&1; then
    while IFS= read -r file; do
      [[ -f "$file" ]] || continue
      value="$(jq -r --arg k "$key" '.env[$k] // empty | strings' "$file" 2>/dev/null)" || continue
      [[ -n "$value" ]] && found="$value"
    done < <(settings_files)
  fi
  printf '%s' "${found:-${!key:-}}"
}

otlp_endpoint() {
  local url proto
  url="$(otel_setting OTEL_EXPORTER_OTLP_LOGS_ENDPOINT)"
  [[ -n "$url" ]] || url="$(otel_setting OTEL_EXPORTER_OTLP_ENDPOINT)"
  if [[ -z "$url" ]]; then
    proto="$(otel_setting OTEL_EXPORTER_OTLP_LOGS_PROTOCOL)"
    [[ -n "$proto" ]] || proto="$(otel_setting OTEL_EXPORTER_OTLP_PROTOCOL)"
    if [[ "$proto" == grpc ]]; then printf '127.0.0.1 4317\n'; else printf '127.0.0.1 4318\n'; fi
    return 0
  fi
  local scheme="" rest="$url"
  if [[ "$url" == *://* ]]; then
    scheme="${url%%://*}"
    rest="${url#*://}"
  fi
  rest="${rest%%/*}"
  rest="${rest##*@}"
  local host port
  if [[ "$rest" =~ ^\[([0-9A-Fa-f:.]+)\](:([0-9]+))?$ || "$rest" =~ ^([A-Za-z0-9.-]+)(:([0-9]+))?$ ]]; then
    host="${BASH_REMATCH[1]}"
    port="${BASH_REMATCH[3]}"
  else
    return 1
  fi
  if [[ -z "$port" ]]; then
    if [[ "$scheme" == https ]]; then port=443; else port=80; fi
  fi
  printf '%s %s\n' "$host" "$port"
}

collector_status() {
  local endpoint host port
  endpoint="$(otlp_endpoint)" || return 1
  read -r host port <<<"$endpoint"
  printf '%s:%s %s\n' "$host" "$port" "$(port_status "$port" "$host")"
}
