#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
# shellcheck source=net-probe.sh
source "$SCRIPT_DIR/net-probe.sh"
FAILED=0
CASE_NUM=0
pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: [%d] %s\n' "$CASE_NUM" "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}
skip_case() { printf 'SKIP: %s\n' "$1" >&2; }
assert_eq() { if [[ "$3" == "$2" ]]; then pass "$1"; else fail "$1" "$2" "$3"; fi; }

readonly FREE_PORT=49732
readonly LISTEN_PORT=49731

server_pid=""
trap 'if [[ -n "$server_pid" ]]; then kill "$server_pid" 2>/dev/null; wait "$server_pid" 2>/dev/null; fi' EXIT

assert_eq "unbound port => free (curl branch)" "free" "$(port_status "$FREE_PORT")"

with_env() {
  (
    unset OTEL_EXPORTER_OTLP_ENDPOINT OTEL_EXPORTER_OTLP_LOGS_ENDPOINT \
      OTEL_EXPORTER_OTLP_PROTOCOL OTEL_EXPORTER_OTLP_LOGS_PROTOCOL
    while [[ "$1" == *=* ]]; do
      export "${1?}"
      shift
    done
    "$@"
  )
}
endpoint() { with_env "$@" otlp_endpoint; }
assert_eq "no endpoint configured => OTLP/HTTP default" "127.0.0.1 4318" "$(endpoint)"
assert_eq "no endpoint, grpc protocol => OTLP/gRPC default" "127.0.0.1 4317" \
  "$(endpoint OTEL_EXPORTER_OTLP_PROTOCOL=grpc)"
assert_eq "configured endpoint port wins over the default" "127.0.0.1 14318" \
  "$(endpoint OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:14318)"
assert_eq "logs endpoint wins, path and userinfo dropped" "collector.internal 4319" \
  "$(endpoint OTEL_EXPORTER_OTLP_ENDPOINT=http://127.0.0.1:14318 \
    OTEL_EXPORTER_OTLP_LOGS_ENDPOINT=https://u:p@collector.internal:4319/v1/logs)"
assert_eq "endpoint with no port => the scheme's port" "collector.internal 443" \
  "$(endpoint OTEL_EXPORTER_OTLP_ENDPOINT=https://collector.internal)"
assert_eq "bracketed IPv6 host" "::1 14318" "$(endpoint 'OTEL_EXPORTER_OTLP_ENDPOINT=http://[::1]:14318')"
assert_eq "unparsable endpoint => non-zero exit" "1" \
  "$(
    endpoint OTEL_EXPORTER_OTLP_ENDPOINT='http://host:port' >/dev/null
    printf '%s' "$?"
  )"
assert_eq "collector_status probes the configured port" "127.0.0.1:$FREE_PORT free" \
  "$(with_env OTEL_EXPORTER_OTLP_ENDPOINT="http://127.0.0.1:$FREE_PORT" collector_status)"

if command -v python3 >/dev/null 2>&1; then
  python3 -m http.server "$LISTEN_PORT" --bind 127.0.0.1 >/dev/null 2>&1 &
  server_pid=$!
  bound=0
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    if [[ "$(port_status "$LISTEN_PORT")" == "listening" ]]; then
      bound=1
      break
    fi
    sleep 0.2
  done

  if [[ "$bound" == "1" ]]; then
    assert_eq "live listener => listening (curl branch)" "listening" "$(port_status "$LISTEN_PORT")"
    assert_eq "live listener => listening (/dev/tcp fallback, curl stripped)" \
      "listening" "$(PATH="" port_status "$LISTEN_PORT")"
    assert_eq "unbound port => free (/dev/tcp fallback, curl stripped)" \
      "free" "$(PATH="" port_status "$FREE_PORT")"
    assert_eq "listener on the configured port, none on 4318 => listening" \
      "127.0.0.1:$LISTEN_PORT listening" \
      "$(with_env OTEL_EXPORTER_OTLP_ENDPOINT="http://127.0.0.1:$LISTEN_PORT" collector_status)"
  else
    skip_case "python3 http.server did not bind $LISTEN_PORT in time"
  fi
else
  skip_case "no python3 for the live-listener sub-cases"
fi

[[ "${FAILED:-0}" -eq 0 ]] || exit 1
exit 0
