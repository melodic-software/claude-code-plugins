#!/usr/bin/env bash

set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/restart-consumer.sh"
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
  [[ -n "${CLAUDE_STUB_VERSION:-}" ]] && echo "$CLAUDE_STUB_VERSION (Claude Code)"
  exit 0
fi
if [[ "${1:-} ${2:-}" == "plugin list" && -n "${CLAUDE_STUB_SLEEP:-}" ]]; then
  sleep "$CLAUDE_STUB_SLEEP"
fi
if [[ "${1:-} ${2:-}" == "plugin list" && -n "${CLAUDE_STUB_PLUGINS:-}" ]]; then
  printf '%s\n' "$CLAUDE_STUB_PLUGINS"
  exit 0
fi
echo '[]'
SH
cat >"$STUBS/gh" <<'SH'
#!/usr/bin/env bash
if [[ -z "${GH_LOG:-}" ]]; then
  echo 'STUB-GH-CALLED' >&2
  exit 1
fi
printf '%s\n' "$*" >>"$GH_LOG"
case "$*" in
*"/comments"*)
  [[ -n "${GH_FAIL_COMMENTS:-}" ]] && exit 1
  case "$*" in
  *"--method POST"* | *"--method PATCH"*) printf '{"id":999,"html_url":"https://example.invalid/c/999"}\n' ;;
  *)
    # GH_COMMENTS_JSON is one page in the REST list-issue-comments shape; a
    # -q/--jq filter is applied to it as gh itself would.
    expr="" prev=""
    for a in "$@"; do
      [[ "$prev" == -q || "$prev" == --jq ]] && expr="$a"
      prev="$a"
    done
    if [[ -n "$expr" ]]; then
      printf '%s\n' "${GH_COMMENTS_JSON:-[]}" | jq -c "$expr"
    else
      printf '%s\n' "${GH_COMMENTS_JSON:-[]}"
    fi
    ;;
  esac
  ;;
*"\"harness-ops:lane-telemetry\" in:body"*)
  if [[ "$*" == *"search/issues"* ]]; then
    jq -cn --argjson i "${GH_TITLE_RESULT:-[]}" --argjson c "${GH_TITLE_INCOMPLETE:-false}" \
      '{total_count: ($i | length), incomplete_results: $c, items: $i}'
  else
    printf '%s\n' "${GH_SEARCH_RESULT:-[]}"
  fi
  ;;
"api user"*)
  [[ -n "${GH_USER_FAIL:-}" ]] && exit 1
  if [[ "$*" == *".type"* ]]; then
    printf '%s %s\n' "${GH_USER_LOGIN:-stub-user}" "${GH_USER_TYPE:-User}"
  else
    printf '%s\n' "${GH_USER_LOGIN:-stub-user}"
  fi
  ;;
*) printf '[]\n' ;;
esac
SH
chmod +x "$STUBS/claude" "$STUBS/gh"
PATH="$STUBS:$PATH"
export PATH

LAUNCH_LOG="$TMP/launcher.log"
LAUNCHER="$TMP/launcher.sh"
cat >"$LAUNCHER" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$LAUNCH_LOG"
exit "${LAUNCHER_RC:-0}"
SH
chmod +x "$LAUNCHER"
export LAUNCH_LOG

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
      "telemetry": { "issue": 42, "marker": "work-items:work-loop" } },
    { "name": "babysit", "prompt": "babysit.md",
      "telemetry": { "issue": 42, "marker": "source-control:babysit-loop" } }
  ]
}
JSON

DATA="$TMP/data"

state_comment() {
  # shellcheck disable=SC2016  # backticks are the literal markdown fence of the telemetry fixture
  printf '<!-- harness-ops:lane-telemetry marker=%s -->\nlane: x\n\n```json\n{"schema":"x@1","cycle":9,"loop_started_at":"2026-07-23T15:00:00Z","restart_request":%s}\n```\n' "$1" "$2"
}

write_telemetry() {
  jq -n \
    --arg w "$(state_comment 'work-items:work-loop' "$2")" \
    --arg b "$(state_comment 'source-control:babysit-loop' "$3")" \
    '{work: [{body: $w}, {body: $b}], babysit: [{body: $w}, {body: $b}]}' >"$1"
}

AGENTS_NONE="$TMP/agents-none.json"
printf '[]\n' >"$AGENTS_NONE"
AGENTS_WORK_UP="$TMP/agents-work-up.json"
printf '[{"name":"work","kind":"background","startedAt":1,"sessionId":"s1"}]\n' >"$AGENTS_WORK_UP"

run_consumer() {
  bash "$SCRIPT" "$@" --config "$CONFIG" --repo "$REPO" --data-dir "$DATA" \
    --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 2>&1
}

TEL="$TMP/tel-1.json"
write_telemetry "$TEL" 'true' 'null'
: >"$LAUNCH_LOG"
OUT="$(run_consumer run --telemetry-json "$TEL" --agents-json "$AGENTS_NONE")"
RC=$?
assert_contains "bare-true request on a stopped lane is a request" "$OUT" "| work | failed |"
assert_contains "the launcher was delegated to with the CONFIG lane name" "$(cat "$LAUNCH_LOG")" "restart work"
assert_contains "a lane with a null request is not restarted" "$OUT" "| babysit | no-request |"
assert_not_contains "the null-request lane was never launched" "$(cat "$LAUNCH_LOG")" "restart babysit"
assert_eq "an unconfirmed relaunch exits 5" "5" "$RC"

: >"$LAUNCH_LOG"
OUT="$(bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" --data-dir "$DATA" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_WORK_UP" 2>&1)"
RC=$?
assert_contains "a lane that is already running is skipped, not restarted" "$OUT" "| work | skipped-running |"
assert_eq "skipping a running lane is not an error" "0" "$RC"
assert_eq "no launch happened for a running lane" "" "$(cat "$LAUNCH_LOG")"

for shape in '1' '"budget"' '{"reason":"cycle-budget","requested_at":"2026-07-26T10:00:00Z"}'; do
  TELS="$TMP/tel-shape.json"
  write_telemetry "$TELS" "$shape" 'null'
  OUT="$(run_consumer check --telemetry-json "$TELS" --agents-json "$AGENTS_NONE")"
  assert_contains "non-null restart_request $shape is a request" "$OUT" "| work | would-restart |"
done
assert_contains "the object form's reason is surfaced in the report" "$OUT" "cycle-budget @ 2026-07-26T10:00:00Z"

LONG_X="$(printf 'x%.0s' {1..300})"
write_telemetry "$TELS" "{\"reason\":\"a|b\`c\\r\\nd$LONG_X\",\"requested_at\":\"t\"}" 'null'
OUT="$(run_consumer check --telemetry-json "$TELS" --agents-json "$AGENTS_NONE")"
ROW="$(grep -F '| work |' <<<"$OUT")"
assert_contains "a hostile reason still reports the request" "$ROW" "| work | would-restart |"
assert_contains "a hostile reason loses its pipe, backtick and line break" "$ROW" "abcd"
assert_not_contains "a hostile reason cannot add a table cell" "$ROW" "a|b"
assert_not_contains "a hostile reason cannot carry a backtick" "$ROW" '`'
assert_eq "a hostile reason stays on the request's one report row" "1" "$(grep -c -F '| work |' <<<"$OUT")"
assert_not_contains "a hostile reason is cut at 200 characters" "$ROW" "$(printf 'x%.0s' {1..200})"

: >"$LAUNCH_LOG"
OUT="$(run_consumer check --telemetry-json "$TEL" --agents-json "$AGENTS_NONE")"
assert_contains "check reports what would restart" "$OUT" "| work | would-restart |"
assert_eq "check launched nothing" "" "$(cat "$LAUNCH_LOG")"

for pair in 951782400=2000-02-29T00:00:00Z 1709251199=2024-02-29T23:59:59Z 4102444799=2099-12-31T23:59:59Z 08=1970-01-01T00:00:08Z; do
  OUT="$(bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" --data-dir "$DATA" \
    --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now "${pair%%=*}" \
    --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
  assert_contains "the report header prints epoch ${pair%%=*} as UTC" "$OUT" " at ${pair#*=} "
done

TEL_NOISE="$TMP/tel-noise.json"
jq '.work = [{body: "plain comment"}, {body: null}] + .work' "$TEL" >"$TEL_NOISE"
OUT="$(run_consumer check --telemetry-json "$TEL_NOISE" --agents-json "$AGENTS_NONE")"
assert_contains "comments without a sentinel do not hide a later request" "$OUT" "| work | would-restart |"

DATA_DRY="$TMP/data-dry"
: >"$LAUNCH_LOG"
OUT="$(bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" --data-dir "$DATA_DRY" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --dry-run --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "dry-run run reports would-restart" "$OUT" "| work | would-restart |"
assert_eq "dry-run launched nothing" "" "$(cat "$LAUNCH_LOG")"
assert_eq "dry-run wrote no ledger" "0" "$(find "$DATA_DRY" -name 'restart-consumer.jsonl' 2>/dev/null | wc -l | tr -d ' ')"

LEDGER="$(find "$DATA" -name 'restart-consumer.jsonl' 2>/dev/null | head -n1)"
assert_contains "the ledger lives under <data-dir>/lanes/<repo-key>/" "$LEDGER" "/lanes/"
assert_eq "every ledger row is valid JSON carrying its lane" "ok" \
  "$(jq -s -e -r 'if (map(select(.lane != null)) | length) == length then "ok" else "bad" end' "$LEDGER" 2>/dev/null)"

DATA_CB="$TMP/data-cb"
KEY="$(printf '%s' "$(git -C "$REPO" rev-parse --show-toplevel)" | git hash-object --stdin)"
mkdir -p "$DATA_CB/lanes/$KEY"
CB_LEDGER="$DATA_CB/lanes/$KEY/restart-consumer.jsonl"
{
  printf '{"epoch":1799990000,"lane":"work","decision":"restarted"}\n'
  printf '{"epoch":1799991000,"lane":"work","decision":"restarted"}\n'
  printf '{"epoch":1799992000,"lane":"work","decision":"skipped-running"}\n'
} >"$CB_LEDGER"
OUT="$(bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" --data-dir "$DATA_CB" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --max-restarts 2 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
RC=$?
assert_contains "two restarts in the window trip a max of 2" "$OUT" "| work | breaker-open |"
assert_eq "an open breaker exits 5" "5" "$RC"
assert_contains "routine ticks do not count toward the breaker" "$OUT" "2 relaunch attempts in the last 24h"

DATA_CB_F="$TMP/data-cb-failed"
mkdir -p "$DATA_CB_F/lanes/$KEY"
{
  printf '{"epoch":1799990000,"lane":"work","decision":"restarted"}\n'
  printf '{"epoch":1799991000,"lane":"work","decision":"failed"}\n'
} >"$DATA_CB_F/lanes/$KEY/restart-consumer.jsonl"
OUT="$(bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" --data-dir "$DATA_CB_F" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --max-restarts 2 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "a failed relaunch spends breaker budget" "$OUT" "| work | breaker-open |"
assert_contains "the failed row is counted as an attempt" "$OUT" "2 relaunch attempts in the last 24h"

DATA_CB_E="$TMP/data-cb-error"
mkdir -p "$DATA_CB_E/lanes/$KEY"
{
  printf '{"epoch":1799990000,"lane":"work","decision":"api-error"}\n'
  printf '{"epoch":1799991000,"lane":"work","decision":"error"}\n'
} >"$DATA_CB_E/lanes/$KEY/restart-consumer.jsonl"
OUT="$(bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" --data-dir "$DATA_CB_E" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --max-restarts 2 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "read failures never spend breaker budget" "$OUT" "| work | would-restart |"

OUT="$(bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" --data-dir "$DATA_CB" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --max-restarts 2 --window-hours 1 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "rows outside the window do not count" "$OUT" "| work | would-restart |"

OUT="$(bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" --data-dir "$DATA_CB" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --max-restarts 0 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "--max-restarts 0 disables the breaker" "$OUT" "| work | would-restart |"

TEL_B="$TMP/tel-b.json"
write_telemetry "$TEL_B" 'null' 'true'
OUT="$(run_consumer check --telemetry-json "$TEL_B" --agents-json "$AGENTS_NONE")"
assert_contains "the babysit marker selects the babysit block" "$OUT" "| babysit | would-restart |"
assert_contains "the work marker still reads its own block" "$OUT" "| work | no-request |"

TEL_INST="$TMP/tel-instance.json"
jq -n \
  --arg w "$(state_comment 'work-items:work-loop@laptop-a' 'true')" \
  --arg b "$(state_comment 'source-control:babysit-loop@laptop-a' 'null')" \
  '{work: [{body: $w}, {body: $b}], babysit: [{body: $w}, {body: $b}]}' >"$TEL_INST"
OUT="$(run_consumer check --telemetry-json "$TEL_INST" --agents-json "$AGENTS_NONE")"
assert_contains "an unpinned binding surfaces a suffixed request without acting" "$OUT" "| work | unbound-instance |"
assert_contains "instance suffix does not cross lane types" "$OUT" "| babysit | no-request |"

: >"$LAUNCH_LOG"
OUT="$(run_consumer run --telemetry-json "$TEL_INST" --agents-json "$AGENTS_NONE")"
RC=$?
assert_eq "a sibling instance's request relaunches nothing" "" "$(cat "$LAUNCH_LOG")"
assert_eq "an observed-only sibling request is not an error" "0" "$RC"

CONFIG_PIN="$TMP/lanes-pin.json"
cat >"$CONFIG_PIN" <<'JSON'
{
  "prompt_dir": ".work/lanes",
  "lanes": [
    { "name": "work", "prompt": "work.md",
      "telemetry": { "issue": 42, "marker": "work-items:work-loop", "instance": "laptop-b" } },
    { "name": "babysit", "prompt": "babysit.md",
      "telemetry": { "issue": 42, "marker": "source-control:babysit-loop@laptop-b" } }
  ]
}
JSON
TEL_PIN="$TMP/tel-pin.json"
jq -n \
  --arg work_a "$(state_comment 'work-items:work-loop@laptop-a' 'true')" \
  --arg work_b "$(state_comment 'work-items:work-loop@laptop-b' 'true')" \
  --arg babysit_a "$(state_comment 'source-control:babysit-loop@laptop-a' 'true')" \
  --arg babysit_b "$(state_comment 'source-control:babysit-loop@laptop-b' 'null')" \
  '{work: [{body: $work_a}, {body: $work_b}], babysit: [{body: $babysit_a}, {body: $babysit_b}]}' >"$TEL_PIN"
OUT="$(bash "$SCRIPT" check --config "$CONFIG_PIN" --repo "$REPO" --data-dir "$DATA" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --telemetry-json "$TEL_PIN" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "an instance pin consumes the pinned writer's request" "$OUT" "| work | would-restart |"
assert_contains "a marker@instance pin ignores a sibling's request" "$OUT" "| babysit | no-request |"

TEL_SUPER="$TMP/tel-superstring.json"
jq -n --arg w "$(state_comment 'work-items:work-loop-v2' 'true')" \
  '{work: [{body: $w}], babysit: []}' >"$TEL_SUPER"
OUT="$(run_consumer check --telemetry-json "$TEL_SUPER" --agents-json "$AGENTS_NONE")"
assert_contains "a superstring lane marker is not adopted" "$OUT" "| work | no-state |"

TEL_MULTI="$TMP/tel-multi-instance.json"
jq -n \
  --arg quiet "$(state_comment 'work-items:work-loop@laptop-a' 'null')" \
  --arg asking "$(state_comment 'work-items:work-loop@laptop-b' 'true')" \
  '{work: [{body: $quiet}, {body: $asking}], babysit: []}' >"$TEL_MULTI"
OUT="$(run_consumer check --telemetry-json "$TEL_MULTI" --agents-json "$AGENTS_NONE")"
assert_contains "a quiet sibling instance does not mask a later request" "$OUT" "| work | unbound-instance |"
assert_contains "the surfaced decision names the asking writer" "$OUT" "laptop-b"

TEL_N="$TMP/tel-none.json"
jq -n '{work: [{body: "restart_request: RESTART NOW, no sentinel here"}], babysit: []}' >"$TEL_N"
OUT="$(run_consumer check --telemetry-json "$TEL_N" --agents-json "$AGENTS_NONE")"
assert_contains "a comment without the sentinel yields no state" "$OUT" "| work | no-state |"
assert_contains "an issue with no comments yields no state" "$OUT" "| babysit | no-state |"

TEL_I="$TMP/tel-inject.json"
jq -n --arg w "$(state_comment 'work-items:work-loop' '"pwned; rm -rf /"')" \
  '{work: [{body: $w}], "not-a-lane": [{body: $w}]}' >"$TEL_I"
: >"$LAUNCH_LOG"
OUT="$(run_consumer run --telemetry-json "$TEL_I" --agents-json "$AGENTS_NONE")"
assert_not_contains "a lane named only in telemetry is never processed" "$OUT" "not-a-lane"
assert_eq "the launcher only ever sees configured lane names" "restart work --config $CONFIG --repo $REPO --data-dir $DATA" \
  "$(head -n1 "$LAUNCH_LOG")"

: >"$LAUNCH_LOG"
OUT="$(LAUNCHER_RC=3 run_consumer run --telemetry-json "$TEL" --agents-json "$AGENTS_NONE")"
RC=$?
assert_contains "a non-zero launcher exit is a failed lane" "$OUT" "| work | failed |"
assert_eq "a failed relaunch exits 5" "5" "$RC"

TEL_BOTH="$TMP/tel-both.json"
write_telemetry "$TEL_BOTH" 'true' 'true'
OUT="$(run_consumer check --lane babysit --telemetry-json "$TEL_BOTH" --agents-json "$AGENTS_NONE")"
assert_contains "--lane keeps the named lane" "$OUT" "| babysit | would-restart |"
assert_not_contains "--lane drops the others" "$OUT" "| work |"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --interval-minutes 20 2>&1)"
RC=$?
assert_eq "print-schedule exits 0" "0" "$RC"
assert_contains "print-schedule emits a schtasks create" "$OUT" "schtasks /Create /TN \"HarnessOps Lane Restart Consumer\""
assert_contains "print-schedule honors --interval-minutes" "$OUT" "/SC MINUTE /MO 20"
assert_contains "print-schedule avoids elevation and stored passwords" "$OUT" "/IT /RL LIMITED"
assert_contains "print-schedule emits the removal command" "$OUT" "schtasks /Delete"
assert_contains "print-schedule covers cold start after reboot" "$OUT" "/SC ONLOGON"
assert_contains "print-schedule names the headless reader" "$OUT" "-p \"/harness-ops:lanes consume-restarts run --effort low\""
assert_not_contains "the scheduled command never defaults to read-only check" "$OUT" "consume-restarts\" --output-format"
assert_contains "print-schedule offers the non-Windows form" "$OUT" "cron form"
assert_contains "print-schedule states that registering is the operator's" "$OUT" "OPERATOR action"

OUT="$(CLAUDE_STUB_VERSION=2.1.259 bash "$SCRIPT" print-schedule --repo "$REPO" 2>&1)"
assert_eq "every scheduled claude -p passes explicit auto, no prompts, and default effort low" "4" \
  "$(grep -c -- 'run --effort low.\{0,2\} --permission-mode auto --permission-prompts none --effort low --output-format text' <<<"$OUT")"
for v in 2.2.0 10.0.0; do
  OUT="$(CLAUDE_STUB_VERSION=$v bash "$SCRIPT" print-schedule --repo "$REPO" 2>&1)"
  assert_contains "CLI $v gets --permission-prompts none" "$OUT" "--permission-prompts none"
done
OUT="$(CLAUDE_STUB_VERSION=2.0.999 bash "$SCRIPT" print-schedule --repo "$REPO" 2>&1)"
assert_not_contains "CLI 2.0.999 never gets --permission-prompts" "$OUT" "--permission-prompts"
OUT="$(CLAUDE_STUB_VERSION=2.1.258 bash "$SCRIPT" print-schedule --repo "$REPO" 2>&1)"
assert_contains "a CLI below the floor still gets explicit auto and default effort low" "$OUT" 'run --effort low" --permission-mode auto --effort low --output-format text'
assert_not_contains "a CLI below the floor never gets --permission-prompts" "$OUT" "--permission-prompts"
OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" 2>&1)"
assert_not_contains "an unreadable CLI version omits --permission-prompts" "$OUT" "--permission-prompts"

bash "$SCRIPT" bogus --repo "$REPO" >/dev/null 2>&1
assert_eq "an unknown action exits 3" "3" "$?"
OUT="$(run_consumer consume-restarts check --max-restarts 0 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE")"
assert_eq "a leading consume-restarts skill token is accepted" "0" "$?"
assert_contains "the token after consume-restarts is the action" "$OUT" "restart-consumer: check"
bash "$SCRIPT" check --repo "$REPO" --max-restarts x >/dev/null 2>&1
assert_eq "a non-numeric --max-restarts exits 3" "3" "$?"
bash "$SCRIPT" check --repo "$REPO" --config >/dev/null 2>&1
assert_eq "a missing option value exits 3" "3" "$?"
OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --interval-minutes 120 2>&1)"
assert_eq "a two-hour interval prints both cron lines on the hour" "2" "$(grep -cF '0 */2 * * * ' <<<"$OUT")"
OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --interval-minutes 7 2>&1)"
assert_eq "an interval cron cannot express prints no cron line, twice a timer" "0 2" "$(grep -cF '* * * *' <<<"$OUT") $(grep -cF 'OnBootSec=1min and OnUnitActiveSec=7min' <<<"$OUT")"
bash "$SCRIPT" print-schedule --repo "$REPO" --interval-minutes 1000 >/dev/null 2>&1
assert_eq "an out-of-range --interval-minutes exits 3" "3" "$?"
bash "$SCRIPT" check --repo "$REPO" --config "$TMP/nope.json" >/dev/null 2>&1
assert_eq "a missing config exits 4" "4" "$?"
bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" --target-repo "../evil" \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" >/dev/null 2>&1
assert_eq "a non owner/name --target-repo exits 3" "3" "$?"

OUT="$(bash "$SCRIPT" --help 2>&1)"
assert_contains "--help lists the run action" "$OUT" "restart-consumer.sh run"

DATA_LG="$TMP/data-ledger"
LG_KEY="$(printf '%s' "$(git -C "$REPO" rev-parse --show-toplevel)" | git hash-object --stdin)"
LG_LEDGER="$DATA_LG/lanes/$LG_KEY/restart-consumer.jsonl"
: >"$LAUNCH_LOG"
bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" --data-dir "$DATA_LG" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_WORK_UP" >/dev/null 2>&1
assert_eq "a run of only routine decisions writes no ledger at all" "0" \
  "$(find "$DATA_LG" -name 'restart-consumer.jsonl' 2>/dev/null | wc -l | tr -d ' ')"

bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" --data-dir "$DATA_LG" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" >/dev/null 2>&1
assert_eq "an incident decision IS ledgered" "1" \
  "$(jq -s -r 'length' "$LG_LEDGER" 2>/dev/null)"
assert_eq "the routine no-request tick of the same run is not" "failed" \
  "$(jq -s -r '.[0].decision' "$LG_LEDGER" 2>/dev/null)"

DATA_CHK="$TMP/data-check"
bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" --data-dir "$DATA_CHK" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" >/dev/null 2>&1
assert_eq "check writes no ledger (it is documented read-only)" "0" \
  "$(find "$DATA_CHK" -name 'restart-consumer.jsonl' 2>/dev/null | wc -l | tr -d ' ')"

DATA_TORN="$TMP/data-torn"
mkdir -p "$DATA_TORN/lanes/$LG_KEY"
{
  printf '{"epoch":1799990000,"lane":"work","decision":"restarted"}\n'
  printf '{"epoch":1799991000,"lane":"work","dec\n'
} >"$DATA_TORN/lanes/$LG_KEY/restart-consumer.jsonl"
OUT="$(bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" --data-dir "$DATA_TORN" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
RC=$?
assert_contains "a torn ledger line trips the breaker rather than clearing it" "$OUT" "| work | breaker-open |"
assert_contains "the corrupt ledger is named in a warning" "$OUT" "run ledger did not parse"
assert_eq "failing closed still exits 5" "5" "$RC"

LOCK_PROBE="$TMP/lock-probe.out"
LOCK_LAUNCHER="$TMP/launcher-lock.sh"
cat >"$LOCK_LAUNCHER" <<SH
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"\$LAUNCH_LOG"
bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" --data-dir "$TMP/data-lock" \\
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \\
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" >"$LOCK_PROBE" 2>&1
printf 'inner-rc=%s\n' "\$?" >>"$LOCK_PROBE"
exit 0
SH
chmod +x "$LOCK_LAUNCHER"
: >"$LAUNCH_LOG"
OUT="$(bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" --data-dir "$TMP/data-lock" \
  --target-repo "owner/name" --launcher "$LOCK_LAUNCHER" --no-telemetry --now 1800000000 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "a concurrent run skips instead of relaunching" "$(cat "$LOCK_PROBE")" "| (none) | lock-held |"
assert_contains "the locked-out run exits 0 (a skipped tick is not a failure)" "$(cat "$LOCK_PROBE")" "inner-rc=0"
assert_not_contains "the locked-out run never reached a lane decision" "$(cat "$LOCK_PROBE")" "| work |"
assert_eq "only the lock holder ever invoked the launcher" "1" "$(grep -c 'restart work' "$LAUNCH_LOG")"
assert_contains "the lock holder itself proceeded normally" "$OUT" "| work |"
assert_eq "the lock is released when the run exits" "0" \
  "$(find "$TMP/data-lock" -name '.restart-consumer-lock' -type d 2>/dev/null | wc -l | tr -d ' ')"

LOCK_STALE="$TMP/data-lock-stale/lanes/$LG_KEY/.restart-consumer-lock"
mkdir -p "$LOCK_STALE"
printf '1799990000\n' >"$LOCK_STALE/acquired-at"
: >"$LAUNCH_LOG"
OUT="$(bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" --data-dir "$TMP/data-lock-stale" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "an abandoned lock is reclaimed, not honored forever" "$OUT" "reclaiming a lock held since epoch"
assert_contains "the reclaiming run then does its work" "$OUT" "| work | failed |"

LOCK_FRESH="$TMP/data-lock-fresh/lanes/$LG_KEY/.restart-consumer-lock"
mkdir -p "$LOCK_FRESH"
: >"$LAUNCH_LOG"
OUT="$(bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" --data-dir "$TMP/data-lock-fresh" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "an unstamped lock is respected, never stolen" "$OUT" "| (none) | lock-held |"
assert_eq "the unstamped lock is dated so it can age out later" "1800000000" \
  "$(tr -d '\r\n' <"$LOCK_FRESH/acquired-at" 2>/dev/null)"
assert_eq "nothing was launched while locked out" "" "$(cat "$LAUNCH_LOG")"

OUT="$(bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" --data-dir "$TMP/data-lock-fresh" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "check runs regardless of a held lock" "$OUT" "| work | would-restart |"

RACE_LOG="$TMP/lock-race.log"
: >"$RACE_LOG"
race_pids=()
for _ in $(seq 16); do
  # shellcheck disable=SC2016  # the inner script expands its own variables
  bash -c 'source "$1"; LOCK_DIR="$2"
    for _ in $(seq 200); do
      take_lock_dir || continue
      printf "in %s\n" "$$" >>"$3"; sleep 0.01; printf "out %s\n" "$$" >>"$3"
      remove_lock_dir
    done' _ "$SCRIPT" "$TMP/race-lock" "$RACE_LOG" &
  race_pids+=($!)
done
race_failed=0
for p in "${race_pids[@]}"; do wait "$p" || race_failed=$((race_failed + 1)); done
assert_eq "every racing acquirer exits 0" "0" "$race_failed"
assert_eq "racing acquirers hold the lock one at a time" "ok" \
  "$(awk '$1=="in"{if(h!="")bad=1;h=$2;n++} $1=="out"{if(h!=$2)bad=1;h=""} END{print (bad||!n||h!="")?"overlap":"ok"}' "$RACE_LOG")"

OUT="$(GH_LOG="$TMP/gh-apierr.log" GH_FAIL_COMMENTS=1 bash "$SCRIPT" check \
  --config "$CONFIG" --repo "$REPO" --data-dir "$TMP/data-apierr" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --agents-json "$AGENTS_NONE" 2>&1)"
RC=$?
assert_contains "a failed comment read is its own decision" "$OUT" "| work | api-error |"
assert_not_contains "a failed comment read is never reported as no-state" "$OUT" "| work | no-state |"
assert_eq "an unreadable lane state exits 5" "5" "$RC"

UNBOUND="$TMP/lanes-unbound.json"
printf '{"prompt_dir": ".work/lanes", "lanes": [{"name": "work", "prompt": "work.md"}]}\n' >"$UNBOUND"
run_unbound() {
  bash "$SCRIPT" check --config "$UNBOUND" --repo "$REPO" --data-dir "$TMP/data-unbound" \
    --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
    --agents-json "$AGENTS_NONE" 2>&1
}
OUT="$(GH_LOG="$TMP/gh-unbound.log" GH_TITLE_INCOMPLETE=true run_unbound)"
RC=$?
assert_contains "an incomplete title search is api-error" "$OUT" "| work | api-error |"
assert_not_contains "an incomplete title search is never no-telemetry" "$OUT" "| work | no-telemetry |"
assert_eq "an incomplete title search exits 5" "5" "$RC"
assert_contains "the title lookup reads REST search" "$(cat "$TMP/gh-unbound.log")" "api --method GET search/issues"
OUT="$(GH_LOG="$TMP/gh-unbound-ok.log" run_unbound)"
assert_contains "a complete empty title search is no-telemetry" "$OUT" "| work | no-telemetry |"

marker_issue() {
  jq -cn --argjson n "$1" --arg l "$2" --arg a "$3" \
    '{number: $n, title: ("Track " + $l + " loop-lane telemetry"), body: ("<!-- harness-ops:lane-telemetry marker=" + $l + " -->\nTracking"), user: {login: $a}}'
}
FOREIGN_WORK="$(marker_issue 10 'work' intruder)"
OWN_WORK="$(marker_issue 20 'work' stub-user)"
GH_OWN="$TMP/gh-unbound-own.log"
OUT="$(GH_LOG="$GH_OWN" GH_TITLE_RESULT="[$FOREIGN_WORK,$OWN_WORK]" run_unbound)"
assert_contains "the write identity's marker match is selected" "$(cat "$GH_OWN")" "issues/20/comments"
assert_not_contains "a lower-numbered foreign marker match is never selected" "$(cat "$GH_OWN")" "issues/10/comments"
assert_contains "the skipped foreign match is named in the output" "$OUT" "#10 by intruder"
assert_not_contains "marker discovery never queries in:title" "$(cat "$GH_OWN")" "in:title"
GH_FOREIGN="$TMP/gh-unbound-foreign.log"
OUT="$(GH_LOG="$GH_FOREIGN" GH_TITLE_RESULT="[$FOREIGN_WORK]" run_unbound)"
assert_contains "only a foreign marker match resolves to no issue" "$OUT" "| work | no-telemetry |"
assert_not_contains "the foreign issue's comments are never read" "$(cat "$GH_FOREIGN")" "issues/10/comments"

AUTHORED="$TMP/lanes-authored.json"
printf '{"prompt_dir": ".work/lanes", "lanes": [{"name": "work", "prompt": "work.md", "telemetry": {"author": "%s"}}]}\n' operator >"$AUTHORED"
GH_AUTHOR="$TMP/gh-authored.log"
OUT="$(GH_LOG="$GH_AUTHOR" GH_TITLE_RESULT="[$FOREIGN_WORK,$(marker_issue 15 'work' operator),$OWN_WORK]" \
  bash "$SCRIPT" check --config "$AUTHORED" --repo "$REPO" --data-dir "$TMP/data-unbound" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "telemetry.author's marker match is selected" "$(cat "$GH_AUTHOR")" "issues/15/comments"
printf '{"prompt_dir": ".work/lanes", "lanes": [{"name": "work", "prompt": "work.md", "telemetry": {"author": "%s"}}]}\n' 'lane-app[bot]' >"$AUTHORED"
OUT="$(GH_LOG="$TMP/gh-authored-bot.log" GH_TITLE_RESULT="[$OWN_WORK]" \
  bash "$SCRIPT" check --config "$AUTHORED" --repo "$REPO" --data-dir "$TMP/data-unbound" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --agents-json "$AGENTS_NONE" 2>&1)"
RC=$?
assert_contains "a bot telemetry.author is a config error" "$OUT" "| work | error |"
assert_eq "a bot telemetry.author exits 3" "3" "$RC"

run_telemetry() {
  bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" --data-dir "$TMP/data-tel" \
    --target-repo "owner/name" --launcher "$LAUNCHER" --now 1800000000 \
    --telemetry-json "$TEL" --agents-json "$AGENTS_WORK_UP" "$@" 2>&1
}

GH_PINNED="$TMP/gh-pinned.log"
OUT="$(GH_LOG="$GH_PINNED" run_telemetry --telemetry-issue 77)"
assert_contains "a pinned --telemetry-issue is used verbatim" "$(cat "$GH_PINNED")" "issues/77/comments"
assert_not_contains "a pinned issue skips discovery entirely" "$(cat "$GH_PINNED")" "in:body"
assert_contains "the upserted body carries the morning-brief header fields" "$(cat "$GH_PINNED")" "last-cycle: 2027-01-15T08:00:00Z"
assert_contains "the upsert is marker-identified for edit-in-place" "$(cat "$GH_PINNED")" "harness-ops:restart-consumer"

GH_SEARCH="$TMP/gh-search.log"
OUT="$(GH_LOG="$GH_SEARCH" GH_SEARCH_RESULT='[{"number":40,"body":"<!-- harness-ops:lane-telemetry marker=work -->"},{"number":55,"body":"<!-- harness-ops:lane-telemetry -->"},{"number":91,"body":"<!-- harness-ops:lane-telemetry -->"}]' run_telemetry)"
assert_contains "unpinned discovery reuses the morning brief's own recurring body-marker search" "$(cat "$GH_SEARCH")" \
  '"harness-ops:lane-telemetry" in:body'
assert_contains "unpinned discovery scopes to the recurring label" "$(cat "$GH_SEARCH")" "--label recurring"
assert_contains "the search hit selects the lowest-numbered aggregate issue, ignoring per-lane markers" "$(cat "$GH_SEARCH")" "issues/55/comments"
assert_not_contains "a lower-numbered per-lane marker issue does not shadow the aggregate issue" "$(cat "$GH_SEARCH")" "issues/40/comments"

GH_FB="$TMP/gh-fallback.log"
OUT="$(GH_LOG="$GH_FB" GH_SEARCH_RESULT='[]' \
  GH_TITLE_RESULT="[$(marker_issue 62 'restart-consumer' intruder),$(marker_issue 63 'restart-consumer' stub-user),$(marker_issue 64 'work' stub-user)]" \
  run_telemetry)"
assert_contains "an empty search falls back to the exact-marker lookup" "$(cat "$GH_FB")" 'label:recurring "harness-ops:lane-telemetry" in:body'
assert_contains "the fallback matches the marker EXACTLY, not fuzzily" "$(cat "$GH_FB")" "issues/63/comments"
assert_not_contains "the fallback skips a marker match the write identity did not open" "$(cat "$GH_FB")" "issues/62/comments"

GH_NONE="$TMP/gh-none.log"
OUT="$(GH_LOG="$GH_NONE" GH_SEARCH_RESULT='[]' GH_TITLE_RESULT='[]' run_telemetry)"
assert_contains "no resolvable issue degrades loudly, naming the fix" "$OUT" "Pass --telemetry-issue N"
assert_not_contains "no resolvable issue means no comment is written anywhere" "$(cat "$GH_NONE")" "--method POST"
assert_contains "the run itself is unaffected by a missing telemetry issue" "$OUT" "| work | skipped-running |"

GH_SLUG="$TMP/gh-slug.log"
OUT="$(GH_LOG="$GH_SLUG" GH_USER_FAIL=1 run_telemetry --telemetry-issue 77 --app-slug lane-app)"
assert_contains "--app-slug is forwarded to the upsert, which then writes" "$(cat "$GH_SLUG")" "--method POST"
GH_NOSLUG="$TMP/gh-noslug.log"
OUT="$(GH_LOG="$GH_NOSLUG" GH_USER_FAIL=1 run_telemetry --telemetry-issue 77)"
assert_not_contains "with no slug the upsert resolves no identity and writes nothing" "$(cat "$GH_NOSLUG")" "--method POST"
assert_contains "the failed upsert is reported" "$OUT" "telemetry upsert failed"

PLUGIN_ROOT="${SCRIPT_DIR%/*/*/*}"
BRIEF="$PLUGIN_ROOT/../work-items/skills/morning-brief/scripts/morning-brief.sh"
for literal in '"harness-ops:lane-telemetry" in:body' 'sort_by(.number) | .[0].number // empty'; do
  assert_contains "the consumer carries the discovery literal [$literal]" "$(cat "$SCRIPT")" "$literal"
  assert_contains "the morning brief carries the SAME literal [$literal]" "$(cat "$BRIEF")" "$literal"
done
assert_not_contains "the consumer uses zero in:title searches" "$(cat "$SCRIPT")" "in:title"
assert_not_contains "the morning brief uses zero in:title searches" "$(cat "$BRIEF")" "in:title"
assert_contains "the consumer's search reads as many issues as the brief's" "$(cat "$SCRIPT")" '"harness-ops:lane-telemetry" in:body'\'' --limit 100'
assert_contains "the brief's search limit is the consumer's" "$(cat "$BRIEF")" 'TELEMETRY_SEARCH_LIMIT=100'

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --data-dir "$DATA" --config "$CONFIG" --write-script 2>&1)"
assert_eq "print-schedule --write-script exits 0" "0" "$?"
TICK="$(sed -n 's/^wrote //p' <<<"$OUT")"
assert_contains "the tick script is written under the passed data dir" "$TICK" "$DATA/lanes/"
assert_contains "the cron entry runs the tick script" "$OUT" "'$TICK'"
assert_contains "the tick finds the installed harness-ops at run time" "$(cat "$TICK")" 'startswith("harness-ops@")'
assert_contains "the tick passes the data dir to the reader" "$(cat "$TICK")" "--data-dir $DATA"
assert_contains "the tick passes the lane config to the reader" "$(cat "$TICK")" "--config $CONFIG"
FAKE_INSTALL="$TMP/install/harness-ops"
mkdir -p "$FAKE_INSTALL/skills/lanes/scripts"
cat >"$FAKE_INSTALL/skills/lanes/scripts/restart-consumer.sh" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$TICK_LOG"
exit 5
SH
TICK_LOG="$TMP/tick.log" CLAUDE_STUB_PLUGINS="[{\"id\":\"harness-ops@m\",\"enabled\":true,\"installPath\":\"$FAKE_INSTALL\"}]" bash "$TICK" >/dev/null 2>&1
assert_eq "the tick exits with the reader's own exit code" "5" "$?"
assert_contains "the tick runs the installed reader's run action" "$(cat "$TMP/tick.log")" "run --repo $REPO"
CLAUDE_STUB_PLUGINS='[{"id":"harness-ops@m","enabled":false,"installPath":"/nonexistent"}]' bash "$TICK" >/dev/null 2>&1
assert_eq "a tick with no enabled harness-ops install exits 4" "4" "$?"
OUT="$(PATH="::relative/bin:$PATH:." bash "$SCRIPT" print-schedule --repo "$REPO" --data-dir "$DATA" --config "$CONFIG" --write-script 2>&1)"
FROZEN="$(sed -n 's/^export PATH=//p' "$TICK")"
assert_not_contains "the frozen PATH keeps no relative entry" ":$FROZEN:" ":relative/bin:"
assert_not_contains "the frozen PATH keeps no empty entry" ":$FROZEN:" "::"
assert_not_contains "the frozen PATH keeps no dot entry" ":$FROZEN:" ":.:"
assert_contains "the frozen PATH keeps the absolute entries" "$FROZEN" "$STUBS"
if command -v timeout >/dev/null 2>&1 || command -v gtimeout >/dev/null 2>&1; then
  OUT="$(LANES_PROBE_TIMEOUT_S=1 bash "$SCRIPT" print-schedule --repo "$REPO" --data-dir "$DATA" --config "$CONFIG" --write-script 2>&1)"
  ERR="$(CLAUDE_STUB_SLEEP=10 CLAUDE_STUB_PLUGINS="[{\"id\":\"harness-ops@m\",\"enabled\":true,\"installPath\":\"$FAKE_INSTALL\"}]" bash "$TICK" 2>&1 >/dev/null)"
  assert_eq "a tick whose plugin list hangs past the bound exits 4" "4" "$?"
  assert_contains "the hung tick names the bound" "$ERR" "gave no answer within 1 s"
  bash "$SCRIPT" print-schedule --repo "$REPO" --data-dir "$DATA" --config "$CONFIG" --write-script >/dev/null 2>&1
fi
bash "$SCRIPT" print-schedule --repo "$REPO" --write-script >/dev/null 2>&1
assert_eq "--write-script without --data-dir exits 3" "3" "$?"
bash "$SCRIPT" check --repo "$REPO" --write-script >/dev/null 2>&1
assert_eq "--write-script outside print-schedule exits 3" "3" "$?"

NOTADIR="$TMP/notadir"
: >"$NOTADIR"
TEL="$TMP/tel-22.json"
write_telemetry "$TEL" 'true' 'null'
OUT="$(bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" --data-dir "$NOTADIR/sub" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
RC=$?
assert_eq "an unusable lock store exits non-zero instead of 0" "4" "$RC"
assert_contains "and says the store is unusable, not that a lock is held" "$OUT" "lock store is unusable"
assert_not_contains "an unusable store is never reported as contention" "$OUT" "| (none) | lock-held |"

KEY="$(printf '%s' "$(git -C "$REPO" rev-parse --show-toplevel)" | git hash-object --stdin)"
LOCKDIR="$DATA/lanes/$KEY/.restart-consumer-lock"
seed_lock() {
  mkdir -p "$LOCKDIR"
  printf '%s\n' "$1" >"$LOCKDIR/acquired-at"
  printf '%s\n' "$2" >"$LOCKDIR/owner-pid"
  rm -f "$LOCKDIR/boot-id"
  [[ -n "${3:-}" ]] && printf '%s\n' "$3" >"$LOCKDIR/boot-id"
}
release_seeded_lock() { rm -rf "$LOCKDIR"; }

TEL="$TMP/tel-23.json"
write_telemetry "$TEL" 'true' 'null'
seed_lock 1799992800 4242 boot-A
OUT="$(RESTART_CONSUMER_FAKE_BOOT_ID='boot-A' RESTART_CONSUMER_FAKE_ALIVE_PIDS='4242' run_consumer run \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE")"
assert_contains "an aged lock whose owner is ALIVE stays held" "$OUT" "| (none) | lock-held |"
assert_contains "and says why it declined to reclaim" "$OUT" "owner (pid 4242) is alive"
assert_not_contains "a live owner's lock is never reclaimed" "$OUT" "reclaiming a lock"

seed_lock 1799992800 "$$" boot-A
: >"$LAUNCH_LOG"
OUT="$(RESTART_CONSUMER_FAKE_BOOT_ID='boot-A' RESTART_CONSUMER_FAKE_ALIVE_PIDS='' run_consumer run --max-restarts 0 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE")"
assert_contains "an aged lock whose owner is GONE is still reclaimed" "$OUT" "reclaiming a lock"
assert_contains "and the reclaiming run goes on to do its work" "$(cat "$LAUNCH_LOG")" "restart work"
release_seeded_lock

seed_lock 1799992800 4242 boot-OLD
: >"$LAUNCH_LOG"
OUT="$(RESTART_CONSUMER_FAKE_BOOT_ID='boot-NEW' RESTART_CONSUMER_FAKE_ALIVE_PIDS='4242' run_consumer run --max-restarts 0 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE")"
assert_contains "a live pid from a PREVIOUS boot is a reused pid, not the owner" "$OUT" "reclaiming a lock"
assert_contains "and the reclaiming run proceeds" "$(cat "$LAUNCH_LOG")" "restart work"
release_seeded_lock

seed_lock 1799992800 4242
OUT="$(RESTART_CONSUMER_FAKE_ALIVE_PIDS='4242' run_consumer run \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE")"
assert_contains "without a boot identity a live pid still defers the reclaim" "$OUT" "| (none) | lock-held |"
release_seeded_lock

seed_lock 1799827200 4242
: >"$LAUNCH_LOG"
OUT="$(RESTART_CONSUMER_FAKE_ALIVE_PIDS='4242' run_consumer run --max-restarts 0 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE")"
assert_contains "past the hard ceiling an unverifiable pid never wedges forever" "$OUT" "reclaiming a lock"
release_seeded_lock

FAIL_STUB="$TMP/stubs-failread"
mkdir -p "$FAIL_STUB"
FAIL_COUNT="$TMP/failread-count"
: >"$FAIL_COUNT"
cat >"$FAIL_STUB/claude" <<'SH'
#!/usr/bin/env bash
# The run's own snapshot succeeds; the pre-mutation re-read fails.
n="$(wc -l <"$FAIL_COUNT" | tr -d ' ')"
echo x >>"$FAIL_COUNT"
if [[ "$n" -eq 0 ]]; then echo '[]'; else exit 1; fi
SH
chmod +x "$FAIL_STUB/claude"
cp "$STUBS/gh" "$FAIL_STUB/gh"
chmod +x "$FAIL_STUB/gh"
TEL="$TMP/tel-28.json"
write_telemetry "$TEL" 'true' 'null'
: >"$LAUNCH_LOG"
OUT="$(FAIL_COUNT="$FAIL_COUNT" PATH="$FAIL_STUB:$PATH" bash "$SCRIPT" run \
  --config "$CONFIG" --repo "$REPO" --data-dir "$DATA" --target-repo "owner/name" \
  --launcher "$LAUNCHER" --no-telemetry --now 1800000000 --max-restarts 0 --telemetry-json "$TEL" 2>&1)"
RC=$?
assert_not_contains "a failed re-read NEVER relaunches on the stale snapshot" "$(cat "$LAUNCH_LOG")" "restart work"
assert_contains "a failed re-read is an error decision" "$OUT" "| work | error |"
assert_contains "and says it refused to act on a stale snapshot" "$OUT" "stale snapshot"
assert_eq "a failed re-read exits non-zero" "5" "$RC"

LEDGER_DIR_PATH="$DATA/lanes/$KEY"
POST_LAUNCHER="$TMP/launcher-eats-ledger.sh"
cat >"$POST_LAUNCHER" <<SH
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"\$LAUNCH_LOG"
# Storage goes away mid-launch, after ledger_writable already succeeded.
rm -f '$LEDGER_DIR_PATH/restart-consumer.jsonl'
mkdir -p '$LEDGER_DIR_PATH/restart-consumer.jsonl'
exit 0
SH
chmod +x "$POST_LAUNCHER"
TEL="$TMP/tel-29.json"
write_telemetry "$TEL" 'true' 'null'
: >"$LAUNCH_LOG"
POST_STUB="$TMP/stubs-postledger"
mkdir -p "$POST_STUB"
POST_COUNT="$TMP/post-count"
: >"$POST_COUNT"
cat >"$POST_STUB/claude" <<'SH'
#!/usr/bin/env bash
n="$(wc -l <"$POST_COUNT" | tr -d ' ')"
echo x >>"$POST_COUNT"
if [[ "$n" -lt 2 ]]; then
  echo '[]'
else
  echo '[{"name":"work","kind":"background","startedAt":1,"sessionId":"post"}]'
fi
SH
chmod +x "$POST_STUB/claude"
cp "$STUBS/gh" "$POST_STUB/gh"
chmod +x "$POST_STUB/gh"
OUT="$(POST_COUNT="$POST_COUNT" PATH="$POST_STUB:$PATH" bash "$SCRIPT" run \
  --config "$CONFIG" --repo "$REPO" --data-dir "$DATA" \
  --target-repo "owner/name" --launcher "$POST_LAUNCHER" --no-telemetry --now 1800000000 \
  --max-restarts 0 --telemetry-json "$TEL" 2>&1)"
RC=$?
assert_contains "the launcher DID run, so the relaunch really happened" "$(cat "$LAUNCH_LOG")" "restart work"
assert_contains "a post-launch ledger failure is reported, not swallowed" "$OUT" "breaker row could not be written"
assert_eq "a post-launch ledger failure exits non-zero" "5" "$RC"
rm -rf "$LEDGER_DIR_PATH/restart-consumer.jsonl"

BADTEL="$TMP/tel-24-malformed.json"
printf '{"work": [ THIS IS NOT JSON\n' >"$BADTEL"
OUT="$(run_consumer run --telemetry-json "$BADTEL" --agents-json "$AGENTS_NONE")"
assert_not_contains "malformed offline telemetry is NOT reported as no-state" "$OUT" "| work | no-state |"
assert_contains "malformed offline telemetry surfaces as an error decision" "$OUT" "api-error"

MISSINGTEL="$TMP/tel-24-absent.json"
OUT="$(run_consumer run --telemetry-json "$MISSINGTEL" --agents-json "$AGENTS_NONE")"
assert_not_contains "an absent telemetry fixture is NOT reported as no-state" "$OUT" "| work | no-state |"
assert_contains "an absent telemetry fixture surfaces as an error decision" "$OUT" "api-error"

LEDGER_AS_DIR="$DATA/lanes/$KEY/restart-consumer.jsonl"
rm -rf "$LEDGER_AS_DIR"
mkdir -p "$LEDGER_AS_DIR"
TEL="$TMP/tel-25.json"
write_telemetry "$TEL" 'true' 'null'
: >"$LAUNCH_LOG"
OUT="$(run_consumer run --telemetry-json "$TEL" --agents-json "$AGENTS_NONE")"
RC=$?
assert_contains "an unwritable ledger is an error decision, not a warning" "$OUT" "| work | error |"
assert_contains "and the row says why the relaunch was refused" "$OUT" "refusing to relaunch a lane whose attempt cannot be counted"
assert_not_contains "the lane is NOT launched when its attempt cannot be counted" "$(cat "$LAUNCH_LOG")" "restart work"
assert_eq "an unwritable ledger exits non-zero" "5" "$RC"
assert_not_contains "bash's own redirection error never leaks into the report" "$OUT" "Is a directory"
rm -rf "$LEDGER_AS_DIR"

RACE_STUB="$TMP/stubs-race"
mkdir -p "$RACE_STUB"
RACE_COUNT="$TMP/race-count"
: >"$RACE_COUNT"
cat >"$RACE_STUB/claude" <<'SH'
#!/usr/bin/env bash
# First call (the run's snapshot) sees nothing running; every later call — the
# pre-mutation recheck — sees the lane that started in between.
n="$(wc -l <"$RACE_COUNT" | tr -d ' ')"
echo x >>"$RACE_COUNT"
if [[ "$n" -eq 0 ]]; then
  echo '[]'
else
  echo '[{"name":"work","kind":"background","startedAt":1,"sessionId":"race"}]'
fi
SH
chmod +x "$RACE_STUB/claude"
cp "$STUBS/gh" "$RACE_STUB/gh"
chmod +x "$RACE_STUB/gh"
TEL="$TMP/tel-26.json"
write_telemetry "$TEL" 'true' 'null'
: >"$LAUNCH_LOG"
OUT="$(RACE_COUNT="$RACE_COUNT" PATH="$RACE_STUB:$PATH" bash "$SCRIPT" run \
  --config "$CONFIG" --repo "$REPO" --data-dir "$DATA" --target-repo "owner/name" \
  --launcher "$LAUNCHER" --no-telemetry --now 1800000000 --telemetry-json "$TEL" 2>&1)"
assert_contains "a lane that started after the snapshot is skipped, not restarted" "$OUT" "| work | skipped-running |"
assert_contains "and the report says the snapshot was stale" "$OUT" "started after the run's snapshot"
assert_not_contains "a lane alive at mutation time is never stopped-and-relaunched" "$(cat "$LAUNCH_LOG")" "restart work"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --config "$CONFIG" --target-repo "owner/name" 2>&1)"
for form in 'schtasks /Create /TN' 'ONLOGON' '* * * * cd'; do
  line="$(printf '%s\n' "$OUT" | grep -F -- "$form" | grep -F -- 'consume-restarts run' | head -1)"
  assert_contains "the emitted form [$form] keeps --config" "$line" "--config"
  assert_contains "the emitted form [$form] keeps --target-repo" "$line" "--target-repo"
done
OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --data-dir "$DATA" --target-repo "owner/name" --write-script 2>&1)"
assert_contains "the tick script keeps --target-repo" "$(cat "$(sed -n 's/^wrote //p' <<<"$OUT")")" "--target-repo owner/name"
OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" 2>&1)"
assert_not_contains "a defaulted --config is not emitted as noise" "$OUT" "--config"
assert_not_contains "a defaulted --target-repo is not emitted as noise" "$OUT" "--target-repo"

run_default_config() {
  bash "$SCRIPT" check --repo "$REPO" --data-dir "$DATA" --target-repo "owner/name" \
    --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
    --telemetry-json "$TMP/tel-1.json" --agents-json "$AGENTS_NONE" 2>&1
}

OUT="$(run_default_config)"
RC=$?
assert_eq "a missing config exits 4" "4" "$RC"
assert_contains "the default names the lanes/ concern home" "$OUT" \
  "lane config not found: $REPO/.work/lanes/lanes.json"

mkdir -p "$REPO/.work"
cp "$CONFIG" "$REPO/.work/lanes.json"
OUT="$(run_default_config)"
assert_contains "a pre-move config is read rather than failing the scheduled run" "$OUT" \
  "reading the pre-move lane config at $REPO/.work/lanes.json"
assert_contains "the warning names the destination" "$OUT" "$REPO/.work/lanes/"

mkdir -p "$REPO/.work/lanes"
cp "$CONFIG" "$REPO/.work/lanes/lanes.json"
OUT="$(run_default_config)"
assert_not_contains "the lanes/ home wins and nothing warns" "$OUT" "reading the pre-move lane config"

OUT="$(HARNESS_OPS_LANES_CONFIG="$TMP/nowhere.json" run_default_config)"
RC=$?
assert_eq "the env override is not fallen back from" "4" "$RC"
assert_contains "the env override is used verbatim" "$OUT" "lane config not found: $TMP/nowhere.json"
rm -rf "${REPO:?}/.work"

FOREIGN="$TMP/codex-openai-codex"
: >"$LAUNCH_LOG"
HOME="$TMP/home-foreign" CLAUDE_PLUGIN_DATA="$FOREIGN" bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" \
  --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry --now 1800000000 \
  --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" >/dev/null 2>&1
assert_eq "a foreign CLAUDE_PLUGIN_DATA gets no ledger" "absent" "$([[ -e "$FOREIGN" ]] && echo present || echo absent)"
assert_eq "the ledger falls back to the home data dir" "1" \
  "$(find "$TMP/home-foreign/.claude/plugins/data/harness-ops/lanes" -name 'restart-consumer.jsonl' 2>/dev/null | wc -l | tr -d ' ')"

author_comment() {
  jq -n --arg l "$1" --arg b "$(state_comment 'work-items:work-loop' "$2")" \
    '{body: $b, user: {login: $l, type: "User"}}'
}
comments_json() {
  local out=()
  while (($#)); do
    out+=("$(author_comment "$1" "$2")")
    shift 2
  done
  printf '%s\n' "${out[@]}" | jq -s -c .
}
run_network() {
  GH_LOG="$TMP/gh-author.log" bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" \
    --data-dir "$TMP/data-author" --target-repo "owner/name" --launcher "$LAUNCHER" \
    --no-telemetry --now 1800000000 --max-restarts 0 --lane work --agents-json "$AGENTS_NONE" "$@" 2>&1
}

: >"$LAUNCH_LOG"
OUT="$(GH_COMMENTS_JSON="$(comments_json mallory true)" run_network)"
assert_contains "a foreign-author sentinel comment is not lane state" "$OUT" "| work | no-state |"
assert_not_contains "a foreign author's restart_request relaunches nothing" "$(cat "$LAUNCH_LOG")" "restart work"

: >"$LAUNCH_LOG"
OUT="$(GH_COMMENTS_JSON="$(comments_json mallory true stub-user null)" run_network)"
assert_contains "a foreign request beside the lane's own quiet comment is no request" "$OUT" "| work | no-request |"
assert_eq "nothing launched off the foreign request" "" "$(cat "$LAUNCH_LOG")"

: >"$LAUNCH_LOG"
OUT="$(GH_COMMENTS_JSON="$(comments_json mallory null stub-user true)" run_network)"
assert_contains "the write identity's own request is still honored" "$(cat "$LAUNCH_LOG")" "restart work"

: >"$LAUNCH_LOG"
OUT="$(GH_USER_LOGIN=lane_op GH_COMMENTS_JSON="$(comments_json lane_op true)" run_network)"
assert_contains "a User login with an underscore is a valid identity" "$(cat "$LAUNCH_LOG")" "restart work"

: >"$LAUNCH_LOG"
OUT="$(GH_USER_FAIL=1 GH_COMMENTS_JSON="$(comments_json 'lane-app[bot]' true)" run_network --app-slug lane-app)"
assert_contains "a failed gh api user with --app-slug reads <slug>[bot]" "$(cat "$LAUNCH_LOG")" "restart work"

: >"$LAUNCH_LOG"
OUT="$(GH_USER_TYPE=Bot GH_COMMENTS_JSON="$(comments_json 'lane-app[bot]' true)" run_network --app-slug lane-app)"
assert_contains "a Bot report with --app-slug reads <slug>[bot]" "$(cat "$LAUNCH_LOG")" "restart work"
OUT="$(GH_USER_TYPE=Bot GH_COMMENTS_JSON="$(comments_json stub-user true)" run_network --app-slug lane-app)"
assert_contains "under --app-slug the reported Bot login's comments are foreign" "$OUT" "| work | no-state |"

: >"$LAUNCH_LOG"
OUT="$(GH_USER_LOGIN=lane-app GH_USER_TYPE=Bot GH_COMMENTS_JSON="$(comments_json 'lane-app[bot]' true)" run_network)"
assert_contains "a Bot report without --app-slug reads the login plus [bot]" "$(cat "$LAUNCH_LOG")" "restart work"

: >"$LAUNCH_LOG"
OUT="$(GH_USER_FAIL=1 GH_COMMENTS_JSON="$(comments_json stub-user true)" run_network)"
RC=$?
assert_eq "no resolvable write identity exits 4" "4" "$RC"
assert_contains "the failure names the fix" "$OUT" "pass --app-slug"
assert_not_contains "no lane is evaluated without an identity" "$OUT" "| work |"
assert_eq "nothing launched without an identity" "" "$(cat "$LAUNCH_LOG")"

OUT="$(run_network --app-slug 'Bad Slug')"
RC=$?
assert_eq "an invalid --app-slug is rejected" "3" "$RC"

# shellcheck disable=SC2016 # the literal, unexpanded placeholder is the input
PLACEHOLDER_SLUG='${user_config.lane_app_slug}'
for UNSET_SLUG in "$PLACEHOLDER_SLUG" ''; do
  : >"$LAUNCH_LOG"
  OUT="$(GH_USER_LOGIN=lane-app GH_USER_TYPE=Bot GH_COMMENTS_JSON="$(comments_json 'lane-app[bot]' true)" run_network --app-slug "$UNSET_SLUG")"
  assert_not_contains "slug '$UNSET_SLUG' is not refused" "$OUT" "must be a GitHub App slug"
  assert_contains "slug '$UNSET_SLUG' reads the Bot login plus [bot], as with no slug" "$(cat "$LAUNCH_LOG")" "restart work"
  : >"$LAUNCH_LOG"
  OUT="$(GH_USER_FAIL=1 GH_COMMENTS_JSON="$(comments_json stub-user true)" run_network --app-slug "$UNSET_SLUG")"
  RC=$?
  assert_eq "slug '$UNSET_SLUG' with a failed gh api user leaves no identity, exit 4" "4" "$RC"
  assert_contains "slug '$UNSET_SLUG' with no identity names the fix" "$OUT" "pass --app-slug"
  assert_eq "slug '$UNSET_SLUG' with no identity launches nothing" "" "$(cat "$LAUNCH_LOG")"
  OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --app-slug "$UNSET_SLUG" 2>&1)"
  assert_not_contains "slug '$UNSET_SLUG' does not reach the scheduled command" "$OUT" "--app-slug"
done
OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --app-slug="$PLACEHOLDER_SLUG" 2>&1)"
assert_not_contains "--app-slug=<placeholder> does not reach the scheduled command" "$OUT" "--app-slug"
OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --app-slug 2>&1)"
RC=$?
assert_eq "--app-slug with no value at all is still rejected" "3" "$RC"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --app-slug lane-app 2>&1)"
assert_contains "a passed --app-slug survives into the scheduled command" "$OUT" "--app-slug lane-app"

OUT="$(run_under_gh_cool_down "$TMP/cool" run_consumer run --agents-json "$AGENTS_NONE")"
RC=$?
assert_contains "a live GitHub cool-down leaves the write identity unresolved" "$OUT" "cannot resolve the lanes' write identity"
assert_eq "a live GitHub cool-down exits 4" 4 "$RC"
assert_eq "a live GitHub cool-down: gh goes through lib/gh.sh and is not called" absent "$([[ -e "$TMP/cool/gh-called" ]] && echo present || echo absent)"

printf '\n%d case(s), %d failure(s)\n' "$CASE_NUM" "$FAILED"
((FAILED == 0)) || exit 1
