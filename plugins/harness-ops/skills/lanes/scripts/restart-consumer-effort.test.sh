#!/usr/bin/env bash

set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_CODE_EFFORT_LEVEL
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/restart-consumer.sh"
TMP="$(mktemp -d)"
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
echo '[]'
SH
cat >"$STUBS/gh" <<'SH'
#!/usr/bin/env bash
[[ -n "${GH_LOG:-}" ]] && printf '%s\n' "$*" >>"$GH_LOG"
case "$*" in
  *"/comments"*)
    case "$*" in
      *"--method POST"* | *"--method PATCH"*) printf '{"id":999,"html_url":"https://example.invalid/c/999"}\n' ;;
      *) printf '[]\n' ;;
    esac
    ;;
  "api user"*)
    printf 'stub-user User\n'
    ;;
  *) printf '[]\n' ;;
esac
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

TEL="$TMP/tel.json"
# shellcheck disable=SC2016  # backticks are the literal markdown fence of the telemetry fixture
BODY='<!-- harness-ops:lane-telemetry marker=work-items:work-loop -->\nlane: x\n\n```json\n{"schema":"x@1","cycle":1,"restart_request":true}\n```\n'
jq -n --arg w "$(printf '%b' "$BODY")" '{work: [{body: $w}]}' >"$TEL"

AGENTS_NONE="$TMP/agents-none.json"
printf '[]\n' >"$AGENTS_NONE"

DATA="$TMP/data"

# --- Default behavior (unset effort and model) ---

OUT="$(CLAUDE_STUB_VERSION=2.1.259 bash "$SCRIPT" print-schedule --repo "$REPO" 2>&1)"
RC=$?
assert_eq "default print-schedule exits 0" "0" "$RC"
assert_not_contains "default print-schedule does not emit --effort" "$OUT" "--effort"
assert_not_contains "default print-schedule does not emit --model" "$OUT" "--model"
assert_contains "default print-schedule records model=default effort=unset cli_version" \
  "$OUT" "resolved: model=default effort=unset cli_version=2.1.259"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" 2>&1)"
assert_contains "unreadable claude --version records cli_version=unknown" \
  "$OUT" "resolved: model=default effort=unset cli_version=unknown"

OUT="$(CLAUDE_STUB_VERSION=2.1.259 CLAUDE_CODE_EFFORT_LEVEL=high bash "$SCRIPT" print-schedule --repo "$REPO" 2>&1)"
assert_not_contains "CLAUDE_CODE_EFFORT_LEVEL alone does not inject --effort into scheduled command" "$OUT" "--effort"
assert_contains "CLAUDE_CODE_EFFORT_LEVEL is recorded when --effort is unset" \
  "$OUT" "resolved: model=default effort=high cli_version=2.1.259"

OUT="$(CLAUDE_STUB_VERSION=2.1.259 bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" \
  --data-dir "$DATA" --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry \
  --now 1800000000 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
RC=$?
assert_eq "default check tick exits 0" "0" "$RC"
assert_contains "default check tick logs model=default effort=unset cli_version" \
  "$OUT" "(model=default effort=unset cli_version=2.1.259)"

OUT="$(CLAUDE_STUB_VERSION=2.1.259 CLAUDE_CODE_EFFORT_LEVEL=high bash "$SCRIPT" check --config "$CONFIG" --repo "$REPO" \
  --data-dir "$DATA" --target-repo "owner/name" --launcher "$LAUNCHER" --no-telemetry \
  --now 1800000000 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" 2>&1)"
assert_contains "check tick logs CLAUDE_CODE_EFFORT_LEVEL when --effort is unset" \
  "$OUT" "(model=default effort=high cli_version=2.1.259)"

# --- Explicit --effort medium and --model passthrough ---

OUT="$(CLAUDE_STUB_VERSION=2.1.259 CLAUDE_CODE_EFFORT_LEVEL=high bash "$SCRIPT" print-schedule --repo "$REPO" --effort medium 2>&1)"
RC=$?
assert_eq "print-schedule --effort medium exits 0" "0" "$RC"
assert_eq "all 4 headless claude -p forms carry --effort medium" "4" \
  "$(grep -c -- '--permission-mode auto --permission-prompts none --effort medium --output-format text' <<<"$OUT")"
assert_contains "explicit --effort overrides CLAUDE_CODE_EFFORT_LEVEL in summary" \
  "$OUT" "resolved: model=default effort=medium cli_version=2.1.259"
assert_not_contains "print-schedule --effort medium alone does not emit --model" "$OUT" "--model"

OUT="$(CLAUDE_STUB_VERSION=2.1.259 bash "$SCRIPT" print-schedule --repo "$REPO" --model sonnet --effort medium 2>&1)"
RC=$?
assert_eq "print-schedule --model sonnet --effort medium exits 0" "0" "$RC"
assert_eq "all 4 headless claude -p forms carry --model sonnet --effort medium" "4" \
  "$(grep -c -- '--permission-mode auto --permission-prompts none --model sonnet --effort medium --output-format text' <<<"$OUT")"
assert_contains "print-schedule records explicit model and effort" \
  "$OUT" "resolved: model=sonnet effort=medium cli_version=2.1.259"

for lvl in low medium high xhigh max; do
  OUT="$(CLAUDE_STUB_VERSION=2.1.259 bash "$SCRIPT" print-schedule --repo "$REPO" --effort "$lvl" 2>&1)"
  assert_eq "valid --effort $lvl exits 0" "0" "$?"
  assert_contains "valid --effort $lvl is logged" "$OUT" "effort=$lvl"
done

OUT="$(CLAUDE_STUB_VERSION=2.1.259 bash "$SCRIPT" print-schedule --repo "$REPO" --model=claude-sonnet-5-5 --effort=medium 2>&1)"
assert_eq "--model= and --effort= forms exit 0" "0" "$?"
assert_contains "--model= and --effort= forms are recorded" \
  "$OUT" "resolved: model=claude-sonnet-5-5 effort=medium cli_version=2.1.259"

OUT="$(CLAUDE_STUB_VERSION=2.1.259 bash "$SCRIPT" print-schedule --repo "$REPO" --model 'claude-opus-4-6[1m]' 2>&1)"
assert_eq "model with context-window suffix [1m] exits 0" "0" "$?"
assert_contains "model with [1m] suffix is recorded" \
  "$OUT" "resolved: model=claude-opus-4-6[1m] effort=unset cli_version=2.1.259"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --data-dir "$DATA" --write-script --model sonnet --effort medium 2>&1)"
assert_eq "print-schedule --write-script with --model/--effort exits 0" "0" "$?"
TICK="$(sed -n 's/^wrote //p' <<<"$OUT")"
assert_contains "tick script forwards --model sonnet" "$(cat "$TICK")" "--model sonnet"
assert_contains "tick script forwards --effort medium" "$(cat "$TICK")" "--effort medium"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --data-dir "$DATA" --write-script 2>&1)"
TICK="$(sed -n 's/^wrote //p' <<<"$OUT")"
assert_not_contains "default tick script omits --model" "$(cat "$TICK")" "--model"
assert_not_contains "default tick script omits --effort" "$(cat "$TICK")" "--effort"

# --- Tick output, ledger, and telemetry recording ---

DATA_RUN="$TMP/data-run"
GH_LOG="$TMP/gh-tel.log"
: >"$GH_LOG"
OUT="$(CLAUDE_STUB_VERSION=2.1.259 GH_LOG="$GH_LOG" bash "$SCRIPT" run --config "$CONFIG" --repo "$REPO" \
  --data-dir "$DATA_RUN" --target-repo "owner/name" --launcher "$LAUNCHER" --telemetry-issue 77 \
  --now 1800000000 --telemetry-json "$TEL" --agents-json "$AGENTS_NONE" --model sonnet --effort medium 2>&1)"
assert_contains "run tick summary logs explicit model, effort, and cli_version" \
  "$OUT" "(model=sonnet effort=medium cli_version=2.1.259)"
LEDGER="$(find "$DATA_RUN" -name 'restart-consumer.jsonl' 2>/dev/null | head -n1)"
assert_eq "ledger row records resolved model, effort, and cli_version" "sonnet|medium|2.1.259" \
  "$(jq -r '[.model, .effort, .cli_version] | join("|")' "$LEDGER" 2>/dev/null)"
assert_contains "telemetry upsert records model" "$(cat "$GH_LOG")" "model: sonnet"
assert_contains "telemetry upsert records effort" "$(cat "$GH_LOG")" "effort: medium"
assert_contains "telemetry upsert records cli_version" "$(cat "$GH_LOG")" "cli_version: 2.1.259"

# --- Invalid --effort exits 2 ---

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

# --- Invalid --model exits 3 ---

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --model 2>&1)"
assert_eq "missing value for --model exits 3" "3" "$?"
assert_contains "missing value for --model names --model" "$OUT" "option '--model' requires"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --model= 2>&1)"
assert_eq "empty --model= exits 3" "3" "$?"
assert_contains "empty --model= names --model" "$OUT" "option '--model' requires"

OUT="$(bash "$SCRIPT" print-schedule --repo "$REPO" --model 'sonnet; evil' 2>&1)"
assert_eq "shell metacharacters in --model exit 3" "3" "$?"
assert_contains "invalid --model reports unexpected characters" "$OUT" "invalid --model"

# --- Help surface ---

OUT="$(bash "$SCRIPT" --help 2>&1)"
assert_contains "--help documents --effort" "$OUT" "--effort"
assert_contains "--help documents --model" "$OUT" "--model"

printf '\n%d case(s), %d failure(s)\n' "$CASE_NUM" "$FAILED"
((FAILED == 0)) || exit 1
