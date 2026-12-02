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

otlp_endpoint() {
  local url="${OTEL_EXPORTER_OTLP_LOGS_ENDPOINT:-${OTEL_EXPORTER_OTLP_ENDPOINT:-}}"
  local proto="${OTEL_EXPORTER_OTLP_LOGS_PROTOCOL:-${OTEL_EXPORTER_OTLP_PROTOCOL:-}}"
  if [[ -z "$url" ]]; then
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
