#!/usr/bin/env bash

set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_CODE_EFFORT_LEVEL
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/restart-consumer.sh"
UPSERT="$SCRIPT_DIR/telemetry-upsert.sh"
CLAUDE_VERSION_FIXTURE="$SCRIPT_DIR/fixtures/claude-version.txt"
WORK_LOOP_BODY_FIXTURE="$SCRIPT_DIR/fixtures/work-loop-telemetry-body.txt"
EXPECTED_CLI_VERSION="$(tr -d '\r' <"$CLAUDE_VERSION_FIXTURE" | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s\n      expected: %q\n      got:      %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

STUBS="$TMP/stubs"
mkdir -p "$STUBS"
cat >"$STUBS/claude" <<'SH'
#!/usr/bin/env bash
if [[ "${1:-}" == --version ]]; then
  if [[ -n "${CLAUDE_STUB_VERSION_FILE:-}" && -f "$CLAUDE_STUB_VERSION_FILE" ]]; then
    cat "$CLAUDE_STUB_VERSION_FILE"
  fi
  exit 0
fi
echo '[]'
SH
cat >"$STUBS/gh" <<'SH'
#!/usr/bin/env bash
[[ -n "${GH_LOG:-}" ]] && printf '%s\n' "$*" >>"$GH_LOG"
args=("$@")
method=""
url=""
jq_query=""
body_val=""
seen_api=0
for ((i = 0; i < ${#args[@]}; i++)); do
  case "${args[$i]}" in
    --method) method="${args[$((i + 1))]}" ;;
    --jq) jq_query="${args[$((i + 1))]}" ;;
    -f)
      kv="${args[$((i + 1))]}"
      [[ "$kv" == body=* ]] && body_val="${kv#body=}"
      ;;
    api) seen_api=1 ;;
    repos/* | user | installation/*) ((seen_api)) && [[ -z "$url" ]] && url="${args[$i]}" ;;
  esac
done
if [[ "$url" == "user" ]]; then
  printf 'stub-user User\n'
  exit 0
fi
if [[ -n "$method" && "$url" == */comments* ]]; then
  [[ -n "${GH_CAPTURED_BODY:-}" ]] && printf '%s' "$body_val" >"$GH_CAPTURED_BODY"
  printf '{"id":999,"html_url":"https://example.invalid/c/999"}\n'
  exit 0
fi
if [[ "$url" == */issues/comments/* && "$jq_query" == ".body" ]]; then
  [[ -n "${GH_CAPTURED_BODY:-}" && -f "$GH_CAPTURED_BODY" ]] && cat "$GH_CAPTURED_BODY"
  exit 0
fi
printf '[]\n'
SH
chmod +x "$STUBS/claude" "$STUBS/gh"
PATH="$STUBS:$PATH"
export PATH

LAUNCHER="$TMP/launcher.sh"
cat >"$LAUNCHER" <<'SH'
#!/usr/bin/env bash
exit 0
SH
chmod +x "$LAUNCHER"

REPO="$TMP/repo"
mkdir -p "$REPO"
git -C "$REPO" init -q 2>/dev/null
git -C "$REPO" config user.email t@t.invalid
git -C "$REPO" config user.name t
: >"$REPO/seed"
git -C "$REPO" add seed >/dev/null 2>&1
git -C "$REPO" commit -qm seed >/dev/null 2>&1

CONFIG="$TMP/lanes.json"
cat >"$CONFIG" <<'JSON'
{
  "prompt_dir": ".work/lanes",
  "lanes": [
    { "name": "work", "prompt": "work.md", "model": "opus", "effort": "high",
      "telemetry": { "issue": 42, "marker": "work-items:work-loop" } }
  ]
}
JSON

PRODUCED_BODY="$TMP/produced-work-loop-comment.md"
RESTART_BODY="$TMP/work-loop-restart-body.md"
awk '
  /"schema":"work-items\/loop-state@2"/ {
    sub(/"restart_request":null/, "\"restart_request\":{\"requested_at\":\"2026-07-23T15:05:00Z\",\"reason\":\"cycle-budget\",\"cycle\":12}")
  }
  { print }
' "$WORK_LOOP_BODY_FIXTURE" >"$RESTART_BODY"
GH_CAPTURED_BODY="$PRODUCED_BODY" bash "$UPSERT" \
  --issue 42 --marker "work-items:work-loop" --body-file - --repo "owner/name" \
  <"$RESTART_BODY" >/dev/null 2>&1
assert_eq "telemetry-upsert.sh produces the work-loop fixture comment" "0" "$?"

TEL="$TMP/tel.json"
jq -n --rawfile w "$PRODUCED_BODY" '{work: [{body: $w}]}' >"$TEL"

AGENTS_NONE="$TMP/agents-none.json"
printf '[]\n' >"$AGENTS_NONE"

DATA="$TMP/data"

OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" bash "$SCRIPT" print-schedule --repo "$REPO" 2>&1)"
RC=$?
assert_eq "default print-schedule exits 0" "0" "$RC"
assert_eq "default print-schedule emits --effort low on all 4 headless claude -p forms" "4" \
  "$(grep -c -- '--permission-mode auto --permission-prompts none --effort low --output-format text' <<<"$OUT")"
assert_eq "default print-schedule passes --effort low in all 4 headless skill prompts" "4" \
  "$(grep -c -- 'consume-restarts run --effort low' <<<"$OUT")"
assert_not_contains "default print-schedule does not emit --model" "$OUT" "--model"
assert_contains "default print-schedule records model=default effort=low cli_version" \
  "$OUT" "resolved: model=default effort=low cli_version=$EXPECTED_CLI_VERSION"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" 2>&1)"
assert_contains "unreadable claude --version records cli_version=unknown" \
  "$OUT" "resolved: model=default effort=low cli_version=unknown"

OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" CLAUDE_CODE_EFFORT_LEVEL=high bash "$SCRIPT" print-schedule --repo "$REPO" 2>&1)"
assert_eq "CLAUDE_CODE_EFFORT_LEVEL alone does not override default --effort low in scheduled command" "4" \
  "$(grep -c -- '--permission-mode auto --permission-prompts none --effort low --output-format text' <<<"$OUT")"
assert_not_contains "CLAUDE_CODE_EFFORT_LEVEL alone does not inject --effort high into scheduled command" "$OUT" "--effort high"
assert_contains "CLAUDE_CODE_EFFORT_LEVEL is recorded when --effort is omitted" \
  "$OUT" "resolved: model=default effort=high cli_version=$EXPECTED_CLI_VERSION"

OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" \
  --data-dir "$DATA" --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry \
  --now 1800000000 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
RC=$?
assert_eq "default check tick exits 0" "0" "$RC"
assert_contains "default check tick parses producer telemetry restart_request" "$OUT" "| work | would-restart | cycle-budget @ 2026-07-23T15:05:00Z |"
assert_contains "bare check tick without --effort logs effort=unset" \
  "$OUT" "(model=default effort=unset cli_version=$EXPECTED_CLI_VERSION)"

OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" CLAUDE_CODE_EFFORT_LEVEL=high bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" \
  --data-dir "$DATA" --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry \
  --now 1800000000 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "check tick logs CLAUDE_CODE_EFFORT_LEVEL when --effort is omitted" \
  "$OUT" "(model=default effort=high cli_version=$EXPECTED_CLI_VERSION)"

OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" CLAUDE_CODE_EFFORT_LEVEL=high bash "$SCRIPT" print-schedule --repo "$REPO" --effort medium 2>&1)"
RC=$?
assert_eq "print-schedule --effort medium with CLAUDE_CODE_EFFORT_LEVEL=high exits 0" "0" "$RC"
assert_eq "all 4 headless claude -p forms carry --effort medium" "4" \
  "$(grep -c -- '--permission-mode auto --permission-prompts none --effort medium --output-format text' <<<"$OUT")"
assert_contains "CLAUDE_CODE_EFFORT_LEVEL takes precedence over --effort in summary" \
  "$OUT" "resolved: model=default effort=high cli_version=$EXPECTED_CLI_VERSION"
assert_not_contains "print-schedule --effort medium alone does not emit --model" "$OUT" "--model"

OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" bash "$SCRIPT" print-schedule --repo "$REPO" --model sonnet --effort medium 2>&1)"
RC=$?
assert_eq "print-schedule --model sonnet --effort medium exits 0" "0" "$RC"
assert_eq "all 4 headless claude -p forms carry --model sonnet --effort medium" "4" \
  "$(grep -c -- '--permission-mode auto --permission-prompts none --model sonnet --effort medium --output-format text' <<<"$OUT")"
assert_contains "print-schedule records explicit model and effort when env is unset" \
  "$OUT" "resolved: model=sonnet effort=medium cli_version=$EXPECTED_CLI_VERSION"

for lvl in low medium high xhigh max; do
  OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" bash "$SCRIPT" print-schedule --repo "$REPO" --effort "$lvl" 2>&1)"
  assert_eq "valid --effort $lvl exits 0" "0" "$?"
  assert_contains "valid --effort $lvl is logged" "$OUT" "effort=$lvl"
done

OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" bash "$SCRIPT" print-schedule --repo "$REPO" --model=claude-sonnet-5-5 --effort=medium 2>&1)"
assert_eq "--model= and --effort= forms exit 0" "0" "$?"
assert_contains "--model= and --effort= forms are recorded" \
  "$OUT" "resolved: model=claude-sonnet-5-5 effort=medium cli_version=$EXPECTED_CLI_VERSION"

OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" bash "$SCRIPT" print-schedule --repo "$REPO" --model 'claude-opus-4-6[1m]' 2>&1)"
assert_eq "model with context-window suffix [1m] exits 0" "0" "$?"
assert_contains "model with [1m] suffix is recorded with default effort=low" \
  "$OUT" "resolved: model=claude-opus-4-6[1m] effort=low cli_version=$EXPECTED_CLI_VERSION"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --data-dir "$DATA" --write-script --model sonnet --effort medium 2>&1)"
assert_eq "print-schedule --write-script with --model/--effort exits 0" "0" "$?"
TICK="$(sed -n 's/^wrote //p' <<<"$OUT")"
assert_contains "tick script forwards --model sonnet" "$(cat "$TICK")" "--model sonnet"
assert_contains "tick script forwards --effort medium" "$(cat "$TICK")" "--effort medium"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --data-dir "$DATA" --write-script 2>&1)"
TICK="$(sed -n 's/^wrote //p' <<<"$OUT")"
assert_not_contains "default tick script omits --model" "$(cat "$TICK")" "--model"
assert_not_contains "default tick script omits redundant --effort" "$(cat "$TICK")" "--effort"

DATA_BARE_RUN="$TMP/data-bare-run"
CONSUMER_BARE_BODY="$TMP/consumer-bare-telemetry.md"
OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" GH_CAPTURED_BODY="$CONSUMER_BARE_BODY" bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" \
  --data-dir "$DATA_BARE_RUN" --target-repo "owner/name" --launcher "$LAUNCHER" --telemetry-issue 77 \
  --now 1800000000 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "bare/tick-script run without --effort logs effort=unset" \
  "$OUT" "(model=default effort=unset cli_version=$EXPECTED_CLI_VERSION)"
BARE_LEDGER="$(find "$DATA_BARE_RUN" -name 'restart-consumer.jsonl' 2>/dev/null | head -n1)"
assert_eq "bare/tick-script ledger row records effort=unset" "default|unset|$EXPECTED_CLI_VERSION" \
  "$(jq -r '[.model, .effort, .cli_version] | join("|")' "$BARE_LEDGER" 2>/dev/null)"
assert_contains "bare/tick-script telemetry upsert records effort: unset" "$(cat "$CONSUMER_BARE_BODY")" "effort: unset"

DATA_LOW_RUN="$TMP/data-low-run"
CONSUMER_LOW_BODY="$TMP/consumer-low-telemetry.md"
OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" GH_CAPTURED_BODY="$CONSUMER_LOW_BODY" bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" \
  --data-dir "$DATA_LOW_RUN" --target-repo "owner/name" --launcher "$LAUNCHER" --telemetry-issue 77 \
  --now 1800000000 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" --effort low 2>&1)"
assert_contains "headless run --effort low logs effort=low" \
  "$OUT" "(model=default effort=low cli_version=$EXPECTED_CLI_VERSION)"
LOW_LEDGER="$(find "$DATA_LOW_RUN" -name 'restart-consumer.jsonl' 2>/dev/null | head -n1)"
assert_eq "headless run --effort low ledger row records effort=low" "default|low|$EXPECTED_CLI_VERSION" \
  "$(jq -r '[.model, .effort, .cli_version] | join("|")' "$LOW_LEDGER" 2>/dev/null)"
assert_contains "headless run --effort low telemetry upsert records effort: low" "$(cat "$CONSUMER_LOW_BODY")" "effort: low"

DATA_RUN="$TMP/data-run"
CONSUMER_BODY="$TMP/consumer-telemetry.md"
OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" GH_CAPTURED_BODY="$CONSUMER_BODY" bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" \
  --data-dir "$DATA_RUN" --target-repo "owner/name" --launcher "$LAUNCHER" --telemetry-issue 77 \
  --now 1800000000 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" --model sonnet --effort medium 2>&1)"
assert_contains "run tick summary logs explicit model, effort, and cli_version" \
  "$OUT" "(model=sonnet effort=medium cli_version=$EXPECTED_CLI_VERSION)"
LEDGER="$(find "$DATA_RUN" -name 'restart-consumer.jsonl' 2>/dev/null | head -n1)"
assert_eq "ledger row records resolved model, effort, and cli_version" "sonnet|medium|$EXPECTED_CLI_VERSION" \
  "$(jq -r '[.model, .effort, .cli_version] | join("|")' "$LEDGER" 2>/dev/null)"
assert_contains "telemetry upsert records model" "$(cat "$CONSUMER_BODY")" "model: sonnet"
assert_contains "telemetry upsert records effort" "$(cat "$CONSUMER_BODY")" "effort: medium"
assert_contains "telemetry upsert records cli_version" "$(cat "$CONSUMER_BODY")" "cli_version: $EXPECTED_CLI_VERSION"

DATA_ENV="$TMP/data-env"
CONSUMER_ENV_BODY="$TMP/consumer-env-telemetry.md"
OUT="$(CLAUDE_STUB_VERSION_FILE="$CLAUDE_VERSION_FIXTURE" CLAUDE_CODE_EFFORT_LEVEL=high GH_CAPTURED_BODY="$CONSUMER_ENV_BODY" bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" \
  --data-dir "$DATA_ENV" --target-repo "owner/name" --launcher "$LAUNCHER" --telemetry-issue 77 \
  --now 1800000000 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" --model sonnet --effort medium 2>&1)"
assert_contains "run tick summary prefers CLAUDE_CODE_EFFORT_LEVEL over --effort" \
  "$OUT" "(model=sonnet effort=high cli_version=$EXPECTED_CLI_VERSION)"
ENV_LEDGER="$(find "$DATA_ENV" -name 'restart-consumer.jsonl' 2>/dev/null | head -n1)"
assert_eq "ledger row prefers CLAUDE_CODE_EFFORT_LEVEL over --effort" "sonnet|high|$EXPECTED_CLI_VERSION" \
  "$(jq -r '[.model, .effort, .cli_version] | join("|")' "$ENV_LEDGER" 2>/dev/null)"
assert_contains "telemetry upsert prefers CLAUDE_CODE_EFFORT_LEVEL over --effort" \
  "$(cat "$CONSUMER_ENV_BODY")" "effort: high"

for bad in bogus ultracode "" "HIGH"; do
  OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --effort "$bad" 2>&1)"
  RC=$?
  assert_eq "invalid --effort '$bad' exits 2" "2" "$RC"
  assert_contains "invalid --effort '$bad' names valid levels" "$OUT" "low|medium|high|xhigh|max"
done

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --effort=bogus 2>&1)"
assert_eq "invalid --effort=bogus exits 2" "2" "$?"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --effort= 2>&1)"
assert_eq "empty --effort= exits 2" "2" "$?"

OUT="$(bash "$SCRIPT" check --repo "$REPO" --effort 2>&1)"
assert_eq "missing value for --effort exits 2" "2" "$?"

OUT="$(bash "$SCRIPT" run --repo "$REPO" --effort --dry-run 2>&1)"
assert_eq "option token after --effort exits 2" "2" "$?"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --model 2>&1)"
assert_eq "missing value for --model exits 3" "3" "$?"
assert_contains "missing value for --model names --model" "$OUT" "option '--model' requires"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --model= 2>&1)"
assert_eq "empty --model= exits 3" "3" "$?"
assert_contains "empty --model= names --model" "$OUT" "option '--model' requires"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --model 'sonnet; evil' 2>&1)"
assert_eq "shell metacharacters in --model exit 3" "3" "$?"
assert_contains "invalid --model reports unexpected characters" "$OUT" "invalid --model"

OUT="$(bash "$SCRIPT" --help 2>&1)"
assert_contains "--help documents --effort" "$OUT" "--effort"
assert_contains "--help documents default: low for --effort" "$OUT" "default: low"
assert_contains "--help documents --model" "$OUT" "--model"

printf '\n%d case(s), %d failure(s)\n' "$CASE_NUM" "$FAILED"
((FAILED == 0)) || exit 1
