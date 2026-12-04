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

SINK_POLLS=750

unset HOOK_TELEMETRY_SINK 2>/dev/null || true
out=$(hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write","file":"foo.py","findings":[]}' 2>/dev/null)
rc=$?
if [[ $rc -eq 0 && -z "$out" ]]; then
  ok "sink unset: returns 0 with no output"
else
  fail "sink unset: rc=$rc out=$out"
fi

EMPTY_BIN="$(mktemp -d)"
SINK_FILE2="$WORK/nojq-sink.jsonl"
STUB2="$WORK/nojq-stub.sh"
cat >"$STUB2" <<EOF
#!/bin/bash
while IFS= read -r line || [[ -n "\$line" ]]; do printf '%s\n' "\$line"; done >"$SINK_FILE2"
EOF
chmod +x "$STUB2"
# shellcheck disable=SC2030,SC2031
out_nojq=$(
  export HOOK_TELEMETRY_SINK="$STUB2"
  PATH="$EMPTY_BIN" hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write","file":"foo.py","findings":[]}' 2>/dev/null
  echo $? >"$WORK/nojq.rc"
  wait
)
rc_nojq=$(<"$WORK/nojq.rc")
wait_for_sink "$SINK_FILE2" "$SINK_POLLS" || true
rmdir "$EMPTY_BIN" 2>/dev/null || true
if [[ $rc_nojq -eq 0 && -z "$out_nojq" ]] && [[ -s "$SINK_FILE2" ]] && grep -q '"hook":"sample-hook","hook_event":"PostToolUse","status":"ok"' "$SINK_FILE2"; then
  ok "jq absent (empty PATH): returns 0, empty stdout, envelope delivered by builtin path"
else
  fail "jq absent: rc=$rc_nojq out=[$out_nojq] sink=$(cat "$SINK_FILE2" 2>/dev/null)"
fi

: >"$SINK_FILE2"
# shellcheck disable=SC2030,SC2031,SC2329  # subshell-local jq shadow test
(
  jq() {
    echo "jq was invoked on the builtin path" >&2
    return 127
  }
  export HOOK_TELEMETRY_SINK="$STUB2"
  hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write","file":"foo.py","findings":[]}'
  wait
) 2>"$SINK_FILE2.err"
wait_for_sink "$SINK_FILE2" "$SINK_POLLS" || true
if [[ -s "$SINK_FILE2" ]] && ! grep -q 'jq was invoked' "$SINK_FILE2.err"; then
  ok "jq shadowed: envelope delivered without invoking jq"
else
  fail "jq shadowed: delivered=$([[ -s "$SINK_FILE2" ]] && echo yes || echo no) stderr=$(cat "$SINK_FILE2.err")"
fi
rm -f "$SINK_FILE2" "$SINK_FILE2.err" "$STUB2"

SINK_FILE="$WORK/envelope.jsonl"
HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$SINK_FILE\"")"
export HOOK_TELEMETRY_SINK
data_json='{"tool":"Write","file":"src/foo.py","findings":["src/foo.py:1:8: F401 os imported but unused"]}'
hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" "$data_json" 2>/dev/null
wait_for_sink "$SINK_FILE" "$SINK_POLLS" || true
unset HOOK_TELEMETRY_SINK
if [[ -s "$SINK_FILE" ]]; then
  if check_envelope "$SINK_FILE"; then ok "envelope shape: matches envelope schema"; else fail "envelope shape: $(cat "$SINK_FILE")"; fi
  for subfield in tool file findings; do
    if jq -e ".data | has(\"$subfield\")" "$SINK_FILE" >/dev/null 2>&1; then
      ok "envelope shape: data.$subfield present"
    else
      fail "envelope shape: data.$subfield missing"
    fi
  done
  if [[ "$(jq -r '.schema_version' "$SINK_FILE")" == "1.1" && "$(jq -r '.hook' "$SINK_FILE")" == "sample-hook" &&
    "$(jq -r '.hook_event' "$SINK_FILE")" == "PostToolUse" && "$(jq -r '.status' "$SINK_FILE")" == "ok" ]]; then
    ok "envelope: schema_version=1.1, hook, hook_event, status match"
  else
    fail "envelope fields: $(cat "$SINK_FILE")"
  fi
  ts=$(jq -r '.timestamp' "$SINK_FILE")
  utc_h=$(TZ=UTC date +%H)
  ts_h="${ts:11:2}"
  h_diff=$(((${ts_h#0} - ${utc_h#0} + 24) % 24))
  if [[ "$ts" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] && [[ $h_diff -le 1 || $h_diff -ge 23 ]]; then
    ok "timestamp: UTC RFC3339 Z matches system UTC"
  else
    fail "timestamp: $ts (utc_h=$utc_h)"
  fi
  if jq -e '.duration_ms | type == "number" and . >= 0 and floor == .' "$SINK_FILE" >/dev/null 2>&1; then
    ok "duration_ms: non-negative integer"
  else
    fail "duration_ms: $(jq '.duration_ms' "$SINK_FILE")"
  fi
else
  fail "envelope shape: sink empty"
fi

SINK_FILE2="$WORK/skipped.jsonl"
HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$SINK_FILE2\"")"
export HOOK_TELEMETRY_SINK
hook::emit_telemetry "sample-hook" "PostToolUse" "skipped" "${EPOCHREALTIME:-1.0}" '{"tool":"","file":"","findings":[]}' 2>/dev/null
wait_for_sink "$SINK_FILE2" "$SINK_POLLS" || true
unset HOOK_TELEMETRY_SINK
if [[ -s "$SINK_FILE2" ]] && [[ "$(jq -r '.status' "$SINK_FILE2")" == "skipped" ]]; then
  ok "status skipped: correctly emitted"
else
  fail "status skipped: $(cat "$SINK_FILE2" 2>/dev/null)"
fi

ROOT7="$WORK/root7"
mkdir -p "$ROOT7/.claude/hooks"
REL7=".claude/hooks/sink.sh"
OUT7="$WORK/out7"
printf '#!/usr/bin/env bash\ncat >%q\n' "$OUT7" >"$ROOT7/$REL7"
chmod +x "$ROOT7/$REL7"
HOOK_TELEMETRY_SINK="$REL7" hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write","file":"x.py","findings":[]}' "$ROOT7" 2>/dev/null
wait_for_sink "$OUT7" "$SINK_POLLS" || true
if [[ -s "$OUT7" ]] && [[ "$(jq -r '.hook' "$OUT7")" == "sample-hook" ]]; then
  ok "relative sink: resolved against repo_root arg, envelope delivered"
else
  fail "relative sink: not resolved against repo_root arg"
fi

ROOT8="$WORK/root8"
mkdir -p "$ROOT8/.claude/hooks"
OUT8="$WORK/out8"
printf '#!/usr/bin/env bash\ncat >%q\n' "$OUT8" >"$ROOT8/.claude/hooks/sink.sh"
chmod +x "$ROOT8/.claude/hooks/sink.sh"
CLAUDE_PROJECT_DIR="$ROOT8" HOOK_TELEMETRY_SINK=".claude/hooks/sink.sh" \
  hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write","file":"x.py","findings":[]}' 2>/dev/null
wait_for_sink "$OUT8" "$SINK_POLLS" || true
if [[ -s "$OUT8" ]]; then
  ok "relative sink: resolved against CLAUDE_PROJECT_DIR fallback"
else
  fail "relative sink: CLAUDE_PROJECT_DIR fallback did not resolve"
fi

OUT9="$WORK/out9"
rm -f "$OUT9"
(
  unset CLAUDE_PROJECT_DIR 2>/dev/null || true
  HOOK_TELEMETRY_SINK="relative/no/anchor/sink.sh" \
    hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write","file":"x.py","findings":[]}' 2>/dev/null
)
rc9=$?
sleep 0.2
if [[ $rc9 -eq 0 ]] && [[ ! -s "$OUT9" ]]; then
  ok "relative sink, no anchor: fail-open skip (rc 0, no write)"
else
  fail "relative sink, no anchor: rc=$rc9"
fi

OUT10="$WORK/out10"
ABS10="$(make_sink "cat >\"$OUT10\"")"
HOOK_TELEMETRY_SINK="$ABS10" hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write","file":"x.py","findings":[]}' "/some/ignored/root" 2>/dev/null
wait_for_sink "$OUT10" "$SINK_POLLS" || true
if [[ -s "$OUT10" ]] && [[ "$(jq -r '.hook' "$OUT10")" == "sample-hook" ]]; then
  ok "absolute sink: passes through unchanged (repo_root ignored)"
else
  fail "absolute sink: did not pass through"
fi

mkdir -p "$WORK/repo10b"
for reserved in @session-telemetry @harness-ops; do
  OUT10b="$WORK/out10b-${reserved#@}"
  CFG10b="$WORK/cfg10b-${reserved#@}"
  mkdir -p "$CFG10b/plugins/data/session-telemetry-mkt"
  printf '#!/usr/bin/env bash\ncat >%q\n' "$OUT10b" >"$CFG10b/plugins/data/session-telemetry-mkt/hook-telemetry-sink.sh"
  chmod +x "$CFG10b/plugins/data/session-telemetry-mkt/hook-telemetry-sink.sh"
  printf '#!/usr/bin/env bash\ncat >%q\n' "$OUT10b" >"$WORK/repo10b/$reserved"
  chmod +x "$WORK/repo10b/$reserved"
  (CLAUDE_CONFIG_DIR="$CFG10b" HOOK_TELEMETRY_SINK="$reserved" hook::emit_telemetry "sample-hook" "PostToolUse" "ok" \
    "${EPOCHREALTIME:-1.0}" '{}' "$WORK/repo10b" 2>/dev/null)
  if wait_for_sink "$OUT10b" 25; then
    fail "$reserved: leftover launcher or repo file of that name was run"
  else
    ok "$reserved: sends nothing, as any unknown @ value does"
  fi
done
OUT10b6="$WORK/out10b6"
printf '#!/usr/bin/env bash\ncat >%q\n' "$OUT10b6" >"$WORK/repo10b/@other"
chmod +x "$WORK/repo10b/@other"
(HOOK_TELEMETRY_SINK=@other hook::emit_telemetry "sample-hook" "PostToolUse" "ok" \
  "${EPOCHREALTIME:-1.0}" '{}' "$WORK/repo10b" 2>/dev/null)
if wait_for_sink "$OUT10b6" 25; then
  fail "an unknown @ value was joined onto the repo root and run"
else
  ok "an unknown @ value is reserved: nothing is sent"
fi

if ! HOOK_TELEMETRY_SINK="" hook::telemetry_enabled && HOOK_TELEMETRY_SINK="/some/sink.sh" hook::telemetry_enabled; then
  ok "telemetry_enabled: empty disabled, non-empty enabled"
else
  fail "telemetry_enabled failed"
fi

pretty14c=$(jq -n --arg tool Bash --arg subject 'git commit -m "x"' --arg form '' '{tool:$tool,subject:$subject,form:$form,n:[1,2,{a:null,b:true}],e:{},f:[]}')
SINK3B="$WORK/sink3b.jsonl"
STUB3B="$(make_sink "cat >\"$SINK3B\"")"
hook_event3b=$'Post\tTool\001Use'
# shellcheck disable=SC2030,SC2031
(
  export HOOK_TELEMETRY_SINK="$STUB3B"
  hook::emit_telemetry "sam\"ple" "$hook_event3b" 'ok é' "${EPOCHREALTIME:-1.0}" "$pretty14c" 2>/dev/null
  wait
)
wait_for_sink "$SINK3B" "$SINK_POLLS" || true
if [[ -s "$SINK3B" ]]; then
  lines3b=$(wc -l <"$SINK3B" | tr -d ' ')
  rerender=$(jq -c . "$SINK3B" 2>/dev/null | tr -d '\r')
  raw=$(tr -d '\r' <"$SINK3B")
  if [[ "$lines3b" == 1 && "$raw" == "$rerender" ]] &&
    [[ "$raw" == '{"schema_version":"1.1","timestamp":"'*'","hook":"sam\"ple","hook_event":"Post\tTool\u0001Use","status":"ok é","duration_ms":'*',"data":{"tool":"Bash","subject":"git commit -m \"x\"","form":"","n":[1,2,{"a":null,"b":true}],"e":{},"f":[]}}' ]]; then
    ok "envelope: one compact line, field order, escapes and compacted data match jq"
  else
    fail "envelope (3b): lines=$lines3b raw=[$raw]"
  fi
else
  fail "envelope (3b): sink empty"
fi
: >"$SINK3B"
# shellcheck disable=SC2030,SC2031,SC2329  # subshell-local jq shadow test
(
  jq() {
    echo "fallback invoked jq" >"$SINK3B.err"
    return 127
  }
  export HOOK_TELEMETRY_SINK="$STUB3B"
  hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"a":"\u00e9"}' 2>/dev/null
  wait
)
if grep -q 'fallback invoked jq' "$SINK3B.err" 2>/dev/null && [[ ! -s "$SINK3B" ]]; then # portability-ok: quiet check
  ok "envelope: unprovable data falls back to jq (and fails open when jq fails)"
else
  fail "envelope fallback: marker=$(cat "$SINK3B.err" 2>/dev/null)"
fi
: >"$SINK3B"
# shellcheck disable=SC2030,SC2031
(
  export HOOK_TELEMETRY_SINK="$STUB3B"
  hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"a":"\u00e9"}' 2>/dev/null
  wait
)
wait_for_sink "$SINK3B" "$SINK_POLLS" || true
if [[ "$(jq -r '.data.a' "$SINK3B" 2>/dev/null)" == "é" ]]; then
  ok "envelope: jq fallback delivers decoded data"
else
  fail "envelope fallback with jq: $(cat "$SINK3B")"
fi

corr_payload='{"session_id":"sess-20","prompt_id":"p-20","tool_use_id":"toolu_01ABC","agent_id":"agent-7","cwd":"/x","tool_input":{"file_path":"a.md","content":"{\"session_id\":\"decoy\"}"}}'
corr_sink="$WORK/corr1.jsonl"
INPUT="$corr_payload" HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$corr_sink\"")" \
  hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write","file":"a.md","findings":[]}' 2>/dev/null
wait_for_sink "$corr_sink" "$SINK_POLLS" || true
if [[ -s "$corr_sink" ]] &&
  [[ "$(jq -r '[.session_id,.prompt_id,.tool_use_id,.agent_id] | join(" ")' "$corr_sink")" == "sess-20 p-20 toolu_01ABC agent-7" ]] &&
  [[ "$(jq -r 'keys_unsorted | join(",")' "$corr_sink")" == "schema_version,timestamp,hook,hook_event,status,duration_ms,session_id,prompt_id,tool_use_id,agent_id,data" ]] &&
  [[ "$(jq -r '.data.session_id // "absent"' "$corr_sink")" == "absent" ]]; then
  ok "corr (builtin): copies 4 keys in canonical order without touching data"
else
  fail "corr (builtin): $(cat "$corr_sink" 2>/dev/null)"
fi

corr_sink="$WORK/corr2.jsonl"
INPUT="$corr_payload" HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$corr_sink\"")" \
  hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" $'{\n  "tool": "Write",\n  "file": "a.md",\n  "findings": []\n}' 2>/dev/null
wait_for_sink "$corr_sink" "$SINK_POLLS" || true
if [[ -s "$corr_sink" ]] &&
  [[ "$(jq -r '[.session_id, .prompt_id, .tool_use_id, .agent_id] | join(" ")' "$corr_sink")" == "sess-20 p-20 toolu_01ABC agent-7" ]] &&
  [[ "$(jq -r 'keys_unsorted | join(",")' "$corr_sink")" == "schema_version,timestamp,hook,hook_event,status,duration_ms,session_id,prompt_id,tool_use_id,agent_id,data" ]]; then
  ok "corr (jq path): carries 4 keys in same order"
else
  fail "corr (jq path): $(cat "$corr_sink" 2>/dev/null)"
fi

corr_sink="$WORK/corr3.jsonl"
INPUT='{"session_id":"../escape","prompt_id":"p 1","tool_use_id":"toolu_ok"}' HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$corr_sink\"")" \
  hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write","file":"a.md","findings":[]}' 2>/dev/null
wait_for_sink "$corr_sink" "$SINK_POLLS" || true
if [[ "$(jq -r '[has("session_id"), has("prompt_id"), has("tool_use_id"), has("agent_id")] | join(" ")' "$corr_sink" 2>/dev/null)" == "false false true false" ]]; then
  ok "corr: malformed ids dropped, well-formed one kept"
else
  fail "corr (malformed): $(cat "$corr_sink" 2>/dev/null)"
fi

corr_sink="$WORK/corr4.jsonl"
INPUT='{"session_id":"sess-root","tool_input":{"options":{"prompt_id":"NESTED"}}}' HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$corr_sink\"")" \
  hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write"}' 2>/dev/null
wait_for_sink "$corr_sink" "$SINK_POLLS" || true
if [[ "$(jq -r '[.session_id, (.prompt_id // "absent")] | join(" ")' "$corr_sink" 2>/dev/null)" == "sess-root absent" ]]; then
  ok "corr: nested prompt_id not captured, root session_id kept"
else
  fail "corr (nested key): $(cat "$corr_sink" 2>/dev/null)"
fi

corr_sink="$WORK/corr5.jsonl"
INPUT='{"tool_input":{"n":{"session_id":"NESTED"}},"session_id":"sess-root"}' HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$corr_sink\"")" \
  hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write"}' 2>/dev/null
wait_for_sink "$corr_sink" "$SINK_POLLS" || true
if [[ "$(jq -r '.session_id // "absent"' "$corr_sink" 2>/dev/null)" == "sess-root" ]]; then
  ok "corr: root session_id wins over nested ahead of it"
else
  fail "corr (nested first): $(cat "$corr_sink" 2>/dev/null)"
fi

corr_sink="$WORK/corr6.jsonl"
INPUT='{"session_id":"s-1","prompt_id":"p-1","cwd":"/x","tool_name":"Bash","tool_input":{"command":"npm test","timeout":120000},"tool_response":{"ok":true},"tool_use_id":"toolu_1","agent_id":"a-1"}' \
  HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$corr_sink\"")" \
  hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write"}' 2>/dev/null
wait_for_sink "$corr_sink" "$SINK_POLLS" || true
if [[ "$(jq -r '[.session_id, .prompt_id, .tool_use_id, .agent_id] | join(" ")' "$corr_sink" 2>/dev/null)" == "s-1 p-1 toolu_1 a-1" ]]; then
  ok "corr: all four ids captured with tool_use_id after tool_input"
else
  fail "corr (documented order): $(cat "$corr_sink" 2>/dev/null)"
fi

corr_sink="$WORK/corr7.jsonl"
INPUT='{"items":[{"session_id":"BAD"},{"agent_id":"BAD"}],"session_id":"good","agent_id":"ok"}' \
  HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$corr_sink\"")" \
  hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write"}' 2>/dev/null
wait_for_sink "$corr_sink" "$SINK_POLLS" || true
if [[ "$(jq -r '[.session_id, .agent_id] | join(" ")' "$corr_sink" 2>/dev/null)" == "good ok" ]]; then
  ok "corr: decoys inside a root array are not reached"
else
  fail "corr (array decoy): $(cat "$corr_sink" 2>/dev/null)"
fi

corr_sink="$WORK/corr8.jsonl"
(
  corr_big="$(head -c 1200000 /dev/zero | tr '\0' 'x')"
  INPUT='{"session_id":"s-big","prompt_id":"p-big","tool_input":{"content":"'"$corr_big"'","prompt_id":"NESTED"}}'
  HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$corr_sink\"")" \
    hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write"}' 2>/dev/null
)
wait_for_sink "$corr_sink" "$SINK_POLLS" || true
if [[ "$(jq -r '[.session_id, .prompt_id] | join(" ")' "$corr_sink" 2>/dev/null)" == "s-big p-big" ]]; then
  ok "corr: multi-megabyte payload still yields root ids"
else
  fail "corr (large payload): $(jq -c '{session_id,prompt_id}' "$corr_sink" 2>/dev/null)"
fi

corr_sink="$WORK/corr9.jsonl"
(
  corr_big="$(head -c 1200000 /dev/zero | tr '\0' 'x')"
  # shellcheck disable=SC2034
  INPUT='{"session_id":"s-big","tool_input":{"content":"'"$corr_big"'","session_id":"NESTED"},"tool_use_id":"toolu_past_gate"}'
  HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$corr_sink\"")" \
    hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write"}' 2>/dev/null
)
wait_for_sink "$corr_sink" "$SINK_POLLS" || true
if [[ "$(jq -r '[.session_id, (.tool_use_id // "omitted")] | join(" ")' "$corr_sink" 2>/dev/null)" == "s-big omitted" ]]; then
  ok "corr: past size gate root id holds and no nested one is taken"
else
  fail "corr (past gate): $(jq -c '{session_id,tool_use_id}' "$corr_sink" 2>/dev/null)"
fi

corr_sink="$WORK/corr10.jsonl"
(
  unset INPUT HOOK_TELEMETRY_PAYLOAD
  HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$corr_sink\"")" \
    hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write","file":"a.md","findings":[]}' 2>/dev/null
)
wait_for_sink "$corr_sink" "$SINK_POLLS" || true
if [[ "$(jq -r 'keys_unsorted | join(",")' "$corr_sink" 2>/dev/null)" == "schema_version,timestamp,hook,hook_event,status,duration_ms,data" ]]; then
  ok "corr: no payload, no correlation keys"
else
  fail "corr (no payload): $(cat "$corr_sink" 2>/dev/null)"
fi

corr_sink="$WORK/corr11.jsonl"
INPUT='{"session_id":"from-input"}' HOOK_TELEMETRY_PAYLOAD='{"session_id":"from-payload"}' HOOK_TELEMETRY_SINK="$(make_sink "cat >\"$corr_sink\"")" \
  hook::emit_telemetry "sample-hook" "PostToolUse" "ok" "${EPOCHREALTIME:-1.0}" '{"tool":"Write","file":"a.md","findings":[]}' 2>/dev/null
wait_for_sink "$corr_sink" "$SINK_POLLS" || true
if [[ "$(jq -r '.session_id' "$corr_sink" 2>/dev/null)" == "from-payload" ]]; then
  ok "corr: HOOK_TELEMETRY_PAYLOAD overrides INPUT"
else
  fail "corr: HOOK_TELEMETRY_PAYLOAD override failed"
fi

dj_big=$(jq -c -n '[range(4000) | "finding \(.) ................................"]')
hook::data_json_to dj Write "sub/a.sh" "" findings array "$dj_big"
dj_empty=""
hook::data_json_to dj_empty Write "sub/a.sh" "" findings array '[]'
if [[ "$(printf '%s' "$dj" | jq -r '.findings | length')" == "4000" ]] &&
  ! grep -q '"changed"' <<<"$dj_empty"; then
  ok "data_json_to: empty verdict omits changed and handles large findings array"
else
  fail "data_json_to empty/large failed"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
