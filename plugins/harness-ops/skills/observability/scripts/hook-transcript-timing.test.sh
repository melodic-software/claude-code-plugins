#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/observability/scripts/*.jq
# test-scope: plugins/harness-ops/skills/observability/otel/handoff.sh
# test-scope: docs/contracts/candidate-handoff/candidate-handoff.schema.json
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT="$SCRIPT_DIR/hook-transcript-timing.sh"
readonly FIXTURE="$SCRIPT_DIR/fixtures/hook-timing-transcript.jsonl"
readonly TAB=$'\t'

# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

if ! command -v jq >/dev/null 2>&1; then
  printf 'SKIP: jq not found\n' >&2
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/planted" && cd "$TMP/planted" || exit 2
for module in "$SCRIPT_DIR"/*.jq; do echo planted >"${module##*/}"; done
printf 'Stop\tbash a.sh\n# a comment\nPreToolUse\tbash guard.sh\nPostToolUse\tbash fmt.sh\n\nSessionStart\tbash never.sh\n' >"$TMP/enabled.tsv"

run() {
  out="$(bash "$SCRIPT" "$@" 2>&1)"
  rc=$?
}

run --enabled "$TMP/enabled.tsv" "$FIXTURE"
assert_eq "per-hook view exits 0" 0 "$rc"
assert_contains "Stop a.sh: 3 samples, median 200" "$out" "Stop${TAB}3${TAB}200${TAB}complete${TAB}bash a.sh"
assert_contains "Stop touch-hook: 3 samples, median 300" "$out" "Stop${TAB}3${TAB}300${TAB}complete${TAB}touch hook-ran"
assert_contains "PreToolUse guard.sh: 3 sampled, median 60" "$out" "PreToolUse${TAB}3${TAB}60${TAB}sampled${TAB}bash guard.sh"
assert_contains "PreToolUse lint.sh: 2 sampled, median 70" "$out" "PreToolUse${TAB}2${TAB}70${TAB}sampled${TAB}bash lint.sh"
assert_contains "an attachment without toolUseID counts" "$out" "UserPromptSubmit${TAB}1${TAB}30${TAB}sampled${TAB}bash ctx.sh"
slowest="$(sed -n '/^slowest hook per event/,/^$/p' <<<"$out")"
assert_contains "slowest Stop hook is the touch hook at 300" "$slowest" "Stop${TAB}300${TAB}touch hook-ran"
assert_contains "slowest PreToolUse hook is lint.sh at 70" "$slowest" "PreToolUse${TAB}70${TAB}bash lint.sh"
assert_not_contains "no per-event sum (200 + 300)" "$slowest" "500"
unsampled="$(sed -n '/^unsampled enabled hooks/,$p' <<<"$out")"
assert_contains "enabled PostToolUse hook with no record is unsampled" "$unsampled" "PostToolUse${TAB}bash fmt.sh"
assert_contains "enabled SessionStart hook with no record is unsampled" "$unsampled" "SessionStart${TAB}bash never.sh"
assert_not_contains "a sampled enabled hook is not listed unsampled" "$unsampled" "bash guard.sh"
assert_not_contains "a comment line is not an enabled hook" "$unsampled" "comment"
assert_not_contains "the Stop attachment is not double counted" "$out" "5000"
assert_not_contains "a quoted record in message text is not read" "$out" "99999"
for field in FIXTURE-STDOUT FIXTURE-STDERR FIXTURE-CONTENT; do
  assert_not_contains "hook output $field is never emitted" "$out" "$field"
done
assert_eq "no hook was executed" "absent" "$([[ -e "$TMP/hook-ran" ]] && echo present || echo absent)"

run --latency "$FIXTURE"
assert_eq "latency within the default Stop budget exits 0" 0 "$rc"
assert_contains "Stop p50/p95 from the slowest hook per summary" "$out" "unknown${TAB}Stop${TAB}3${TAB}500${TAB}860${TAB}2000"
assert_contains "PreToolUse is sampled with no budget" "$out" "unknown${TAB}PreToolUse${TAB}3${TAB}80${TAB}116${TAB}n/a${TAB}sampled"

run --latency --budget Stop=800 "$FIXTURE"
assert_eq "Stop p95 860 over an 800 budget exits 1" 1 "$rc"
assert_contains "the over-budget reason is named" "$out" "800${TAB}p95>budget"
run --latency --budget PreToolUse=10 "$FIXTURE"
assert_eq "a budget never flags a sampled event" 0 "$rc"

printf '{"type":"user"}\n' >"$TMP/empty.jsonl"
run "$TMP/empty.jsonl"
assert_eq "a transcript with no hook durations exits 2" 2 "$rc"
assert_contains "and says so" "$out" "no hook durations found"
run "$TMP/missing.jsonl"
assert_eq "a missing transcript exits 2" 2 "$rc"
run --enabled
assert_eq "--enabled without a file exits 2" 2 "$rc"

printf 'PreToolUse\tbash guard.sh\r\n' >"$TMP/crlf.tsv"
run --enabled "$TMP/crlf.tsv" "$FIXTURE"
assert_not_contains "a CRLF enabled list still matches a sampled hook" "$(sed -n '/^unsampled enabled hooks/,$p' <<<"$out")" "bash guard.sh"

ghp='gh''p_'
cat >"$TMP/hostile.jsonl" <<EOF
{"type":"attachment","attachment":{"type":"hook_success","hookEvent":"PreToolUse","durationMs":5,"command":"GITHUB_TOKEN=ghp_secretvalue bash x.sh \u001b[31mHI","toolUseID":"t1"}}
{"type":"system","subtype":"stop_hook_summary","hookInfos":[3,{"durationMs":4,"command":"bash y.sh"}]}
{"type":"attachment","attachment":{"type":"hook_success","hookName":7,"durationMs":2}}
{"type":"attachment","attachment":{"type":"hook_success","hookEvent":"Pre\u009bX\u202eY","durationMs":6,"command":"API_KEY=\"short pw\" api_key=lower curl https://u:pw@h/x ${ghp}Ab3dEf6hIj9lMn2pQr5tUv8xYz1bCd4fGh7k","toolUseID":"t2"}}
{"type":"attachment","attachment":{"type":"hook_success","hookEvent":"PostToolUse","durationMs":7,"command":"node --auth-token=ghp_shortvalue123 --db-password=p/w+1 --api-key=k1 --encryption-key=e1 --key=k2 --auth=a1 --basic-auth=u:p --sort-key=name --cache-key=a monkey=1 hooks/pre-tool-use-guard-for-bash-commands.sh","toolUseID":"t3"}}
EOF
run "$TMP/hostile.jsonl"
assert_eq "malformed hookInfos and hookName still read" 0 "$rc"
assert_contains "the valid entry beside a malformed one is kept" "$out" "Stop${TAB}1${TAB}4${TAB}complete${TAB}bash y.sh"
assert_contains "quoted, lowercase and URL credentials redacted" "$out" "PreXY${TAB}1${TAB}6${TAB}sampled${TAB}API_KEY=[redacted] api_key=[redacted] curl https://[redacted]@h/x [redacted-token]"
assert_not_contains "a bare long token is never printed" "$out" "ghp_Ab3d"
assert_contains "credential flags redacted; --sort-key, --cache-key, other arguments and long file names stay readable" "$out" "node --auth-token=[redacted] --db-password=[redacted] --api-key=[redacted] --encryption-key=[redacted] --key=[redacted] --auth=[redacted] --basic-auth=[redacted] --sort-key=name --cache-key=a monkey=1 hooks/pre-tool-use-guard-for-bash-commands.sh"
assert_not_contains "a short flag token is never printed" "$out" "ghp_shortvalue123"
assert_contains "token assignment redacted" "$out" "GITHUB_TOKEN=[redacted] bash x.sh"
assert_not_contains "token value never printed" "$out" "ghp_secretvalue"
assert_not_contains "control bytes stripped" "$out" $'\e'
cat >"$TMP/home.jsonl" <<'EOF'
{"type":"system","subtype":"stop_hook_summary","hookInfos":[{"durationMs":3000,"command":"bash /Srv/Agent2/Projects/webapp/scripts/lint-hook.sh"},{"durationMs":4000,"command":"bash \"/Srv/Agent2/Projects/webapp/scripts/test-hook.sh\" --key Ab3/Ab3/Ab3/Ab3/Ab3/Ab3/Ab3/Ab3/Ab3/"}]}
EOF
run "$TMP/home.jsonl"
assert_contains "a hook under a mixed-case folder keeps its script name" "$out" "3000${TAB}complete${TAB}bash .../lint-hook.sh"
assert_contains "and its neighbor keeps its own, the key beside it redacted" "$out" "4000${TAB}complete${TAB}bash \".../test-hook.sh\" --key [redacted-token]"
out="$(bash "$SCRIPT" --repo "$TMP" --json --unattended "$TMP/home.jsonl" 2>/dev/null)"
assert_eq "the two hooks get two finding ids" 2 "$(jq '[.candidates[].id] | unique | length' <<<"$out" | tr -d '\r')"
run "$FIXTURE" --enabled "$TMP/enabled.tsv"
assert_eq "--enabled after the transcript, as the usage table writes it, exits 0" 0 "$rc"
assert_contains "and is read as the enabled list" "$out" "PostToolUse${TAB}bash fmt.sh"
run --latency "$FIXTURE"
assert_not_contains "an attachment without toolUseID is no latency firing" "$out" "UserPromptSubmit"
run
assert_eq "no transcript exits 2" 2 "$rc"

REPO_ROOT="${SCRIPT_DIR%/*/*/*/*/*}"
SCHEMA="$REPO_ROOT/docs/contracts/candidate-handoff/candidate-handoff.schema.json"
validate_schema() {
  local label="$1" payload="$2"
  if ! command -v check-jsonschema >/dev/null 2>&1 || [[ ! -f "$SCHEMA" ]]; then
    return 0
  fi
  local tf="$TMP/schema-check.json"
  printf '%s\n' "$payload" >"$tf"
  if check-jsonschema --schemafile "$SCHEMA" "$tf" >/dev/null 2>&1; then
    pass "$label (candidate-handoff/v1 schema valid)"
  else
    fail "$label (candidate-handoff/v1 schema valid)" "schema valid" "$(check-jsonschema --schemafile "$SCHEMA" "$tf" 2>&1)"
  fi
}

REPO_FIX="$TMP/repo-fix"
mkdir -p "$REPO_FIX"
out="$(bash "$SCRIPT" --repo "$REPO_FIX" --json --unattended 2>/dev/null)"
rc=$?
assert_eq "--json --unattended with no transcripts exits 0" 0 "$rc"
assert_contains "no-transcript envelope has status gap" "$out" '"status":"gap"'
assert_contains "no-transcript envelope reports transcript-absent" "$out" '"code":"transcript-absent"'
validate_schema "no-transcript envelope" "$out"

out="$(bash "$SCRIPT" --repo "$REPO_FIX" --json --unattended "$TMP/missing.jsonl" 2>/dev/null)"
rc=$?
assert_eq "--json --unattended with missing transcript exits 0" 0 "$rc"
assert_contains "missing transcript envelope reports transcript-unreadable" "$out" '"code":"transcript-unreadable"'
validate_schema "missing transcript envelope" "$out"

out="$(bash "$SCRIPT" --repo "$REPO_FIX" --json --unattended "$TMP/empty.jsonl" 2>/dev/null)"
rc=$?
assert_eq "--json --unattended on empty transcript exits 0" 0 "$rc"
assert_contains "empty transcript envelope reports no-hook-durations" "$out" '"code":"no-hook-durations"'
validate_schema "empty transcript envelope" "$out"

out="$(bash "$SCRIPT" --latency --budget Stop=800 --repo "$REPO_FIX" --json "$FIXTURE" 2>/dev/null)"
rc=$?
assert_eq "plain --latency --json over budget exits 1" 1 "$rc"
assert_contains "plain --latency --json reports p95>budget" "$out" '"reason":"p95>budget"'

out="$(bash "$SCRIPT" --latency --budget Stop=800 --repo "$REPO_FIX" --json --unattended "$FIXTURE" 2>/dev/null)"
rc=$?
assert_eq "--latency --json --unattended over budget exits 0" 0 "$rc"
assert_contains "latency envelope emits hook-transcript-latency candidate" "$out" '"dimension":"hook-transcript-latency"'
validate_schema "latency over-budget envelope" "$out"

out="$(bash "$SCRIPT" --enabled "$TMP/enabled.tsv" --repo "$REPO_FIX" --json --unattended "$FIXTURE" 2>/dev/null)"
rc=$?
assert_eq "hooks --enabled --json --unattended exits 0" 0 "$rc"
assert_contains "hooks envelope reports unsampled-hooks gap" "$out" '"code":"unsampled-hooks"'
assert_contains "hooks envelope status partial" "$out" '"status":"partial"'
validate_schema "hooks partial envelope" "$out"

out="$(bash "$SCRIPT" --repo "$REPO_FIX" --json "$TMP/hostile.jsonl" 2>/dev/null)"
rc=$?
assert_eq "hostile transcript plain --json exits 0" 0 "$rc"
assert_not_contains "hostile JSON redacts token" "$out" "ghp_secretvalue"
assert_not_contains "hostile JSON redacts long token" "$out" "ghp_Ab3d"

bash "$SCRIPT" --repo "$TMP/no-such-repo" --json --unattended >/dev/null 2>&1
assert_eq "unreadable --repo exits 2" 2 "$?"

printf '\n%d case(s), %d failed\n' "$CASE_NUM" "$FAILED"
((FAILED == 0))
