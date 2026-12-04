#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-telemetry.sh
source "$LIB_DIR/hook-telemetry.sh"
# shellcheck source=hook-test-sink.sh
source "$LIB_DIR/hook-test-sink.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

PASS=0
FAIL=0
ok() {
  PASS=$((PASS + 1))
  printf 'ok: %s\n' "$1"
}
fail() {
  FAIL=$((FAIL + 1))
  printf 'FAIL: %s\n' "$*" >&2
}

if HOOK_TELEMETRY_SINK="" hook::telemetry_enabled; then
  fail "telemetry_enabled should be false when unset"
else
  ok "telemetry_enabled detects unset sink"
fi

dj=""
hook::data_json_to dj "Write" "a.sh" "true" "notes" "str" "ok"
if [[ "$dj" == '{"tool":"Write","file":"a.sh","notes":"ok","changed":true}' ]]; then
  ok "data_json_to encodes structured JSON"
else
  fail "data_json_to: $dj"
fi

hook::append_jsonl "$WORK/log.jsonl" '{"n":1}'
hook::append_jsonl "$WORK/log.jsonl" '{"n":2}'
if [[ "$(wc -l <"$WORK/log.jsonl" | tr -d ' ')" == "2" ]]; then
  ok "append_jsonl appends JSON lines"
else
  fail "append_jsonl line count"
fi

SINK="$WORK/sink.sh"
OUT="$WORK/events.jsonl"
cat >"$SINK" <<EOF
#!/usr/bin/env bash
cat >>"$OUT"
EOF
chmod +x "$SINK"
HOOK_TELEMETRY_SINK="$SINK" HOOK_TELEMETRY_PAYLOAD='{"session_id":"s1"}' \
  hook::emit_telemetry "demo" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" "$dj" "$WORK"
wait
wait_for_sink "$OUT" 500 || true
if [[ -s "$OUT" ]] && grep -q '"hook":"demo"' "$OUT" && grep -q '"session_id":"s1"' "$OUT"; then
  ok "emit_telemetry delivers envelope with correlation id"
else
  fail "emit_telemetry failed: $(cat "$OUT" 2>/dev/null)"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
