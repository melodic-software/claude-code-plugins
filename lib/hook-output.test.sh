#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=hook-output.sh
source "$LIB_DIR/hook-output.sh"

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

if CLAUDE_PLUGIN_OPTION_DEMO_ENABLED=false hook::is_enabled DEMO; then
  fail "is_enabled should return 1 when false"
else
  ok "is_enabled reads CLAUDE_PLUGIN_OPTION_<NAME>_ENABLED"
fi

out=$(hook::emit_channels "PreToolUse" "ctx" "msg")
if [[ "$out" == '{"hookSpecificOutput":{"hookEventName":"PreToolUse","additionalContext":"ctx"},"systemMessage":"msg"}' ]]; then
  ok "emit_channels emits hookSpecificOutput and systemMessage"
else
  fail "emit_channels: $out"
fi

export CLAUDE_PLUGIN_DATA="$WORK/data"
mkdir -p "$CLAUDE_PLUGIN_DATA"
payload='{"session_id":"s1","agent_id":"a1"}'
if hook::notice_once "demo-key" "$payload" && ! hook::notice_once "demo-key" "$payload"; then
  ok "notice_once suppresses repeat notices for same session+agent"
else
  fail "notice_once failed"
fi

if hook::once_per_file "k" "$payload" "$WORK/f1" && ! hook::once_per_file "k" "$payload" "$WORK/f1"; then
  ok "once_per_file suppresses repeat per-file notice"
else
  fail "once_per_file failed"
fi

taken="" ft=""
hook::ctx_reset
hook::ctx_append "line1"
hook::ctx_append "line2"
hook::ctx_take_to taken
if [[ "$taken" == $'line1\nline2' ]]; then ok "ctx_append and ctx_take_to buffer and flush"; else fail "ctx_take_to: $taken"; fi

hook::findings_to ft "h:" $'1:1 E1 a\n2:2 E2 b' --max 1 --more "more"
if [[ "$ft" == *"... and 1 more (more)"* ]]; then ok "findings_to caps output and appends overflow"; else fail "findings_to: $ft"; fi

notice=$(hook::emit_skip_notice PostToolUse 'my-plugin: tool "x" missing — skipped')
if jq -e '.hookSpecificOutput.hookEventName == "PostToolUse"
  and (.hookSpecificOutput.additionalContext | contains("missing"))
  and (.systemMessage | contains("missing"))' <<<"$notice" >/dev/null 2>&1; then
  ok "emit_skip_notice: valid JSON with both channels"
else
  fail "emit_skip_notice: $notice"
fi

EMPTY15="$WORK/empty15"
mkdir -p "$EMPTY15"
notice_nojq=$(PATH="$EMPTY15" hook::emit_skip_notice PostToolUse "p: jq missing")
if [[ "$notice_nojq" == *'"systemMessage":"p: jq missing"'* ]]; then
  ok "emit_skip_notice: emits without external binaries"
else
  fail "emit_skip_notice no-jq: $notice_nojq"
fi

if [[ -z "$(hook::emit_channels PostToolUse "" "")" ]]; then
  ok "emit_channels: both empty -> no output"
else
  fail "emit_channels: emitted on empty"
fi

sysmsg=$(hook::emit_system_message 'notify: jq missing')
if jq -e '.systemMessage == "notify: jq missing" and (has("hookSpecificOutput") | not)' <<<"$sysmsg" >/dev/null 2>&1; then
  ok "emit_system_message: systemMessage-only shape"
else
  fail "emit_system_message: $sysmsg"
fi

ed_doc=$(hook::emit_document '{"a":1}')
ed_seen=$(
  # shellcheck disable=SC2329  # subshell-local override invoked by hook::emit_channels
  hook::emit_document() { printf '<%s>' "$1"; }
  hook::emit_channels PostToolUse "c1" ""
  hook::emit_channels PostToolUse "" "s2"
)
if [[ "$ed_doc" == '{"a":1}' && "$ed_seen" == '<{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"c1"}}><{"systemMessage":"s2"}>' ]]; then
  ok "emit_document: override collects every document emit_channels builds"
else
  fail "emit_document override: $ed_doc / $ed_seen"
fi

cf_shim="$WORK/cf-shim"
mkdir -p "$cf_shim"
if real_jq=$(type -P jq 2>/dev/null); then
  printf '#!/usr/bin/env bash\nprintf "jq\\n" >>%q\nexec %q "$@"\n' "$cf_shim/log" "$real_jq" >"$cf_shim/jq"
  chmod +x "$cf_shim/jq"
  hook::ctx_reset
  hook::ctx_append "census line"
  cf_flush=$(
    PATH="$cf_shim:$PATH" hook::ctx_flush PostToolUse
    printf X
  )
  if [[ ! -f "$cf_shim/log" && "$cf_flush" == '{"hookSpecificOutput":{"hookEventName":"PostToolUse","additionalContext":"census line"}}'$'\nX' ]]; then
    ok "ctx_flush: builds document in-shell without spawning jq"
  else
    fail "ctx_flush census: $cf_flush"
  fi
fi

DATA_RACE="$WORK/race"
mkdir -p "$DATA_RACE"
race_probe() {
  CLAUDE_PLUGIN_DATA="$DATA_RACE" hook::notice_once race "{\"session_id\":\"sess-r\",\"agent_id\":\"agent-$1\"}" >/dev/null || true
  [[ "${HOOK_NOTICE_TO_USER:-0}" == 1 ]] && : >"$DATA_RACE/user.$1"
  [[ "${HOOK_NOTICE_TO_MODEL:-0}" == 1 ]] && : >"$DATA_RACE/model.$1"
  return 0
}
for r in 1 2 3 4 5 6 7 8 9 10 11 12; do
  race_probe "$r" &
done
wait
shopt -s nullglob
race_users=("$DATA_RACE"/user.*)
race_models=("$DATA_RACE"/model.*)
shopt -u nullglob
if [[ "${#race_users[@]}" -eq 1 && "${#race_models[@]}" -eq 12 ]]; then
  ok "notice_once: racing agents send user notice once and each its model notice"
else
  fail "notice_once race: user=${#race_users[@]} model=${#race_models[@]}"
fi

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
((FAIL == 0))
