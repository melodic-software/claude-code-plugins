#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/run-pass.sh .github/workflows/pr-run-plugin-evals-leg.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/run-pass.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

out="$(MAX_COST=99 bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::max-cost-usd must be a whole number from 1 to 12"* ]]; then
  ok "rejects max-cost-usd above 12"
else
  fail "bad max-cost: rc=$rc out='$out'"
fi

BIN="$TMP_ROOT/bin"
mkdir -p "$BIN" "$TMP_ROOT/home" "$TMP_ROOT/runner"
cat >"$BIN/claude" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$CAPTURED_ARGS"
exit 0
SH
chmod +x "$BIN/claude"

args_file="$TMP_ROOT/args"
out="$(PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" RUNNER_TEMP="$TMP_ROOT/runner" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 LANE_API_KEY=sk-key CLAUDE_CODE_OAUTH_TOKEN="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  DIR=/tmp/plugin TAGS="smoke" CASE="c1" ABLATION=none OUT="$TMP_ROOT/pass" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"claude plugin eval exited 0"* ]] &&
  grep -qF -- '--ablation none' "$args_file" && grep -qF -- '--case c1' "$args_file"; then
  ok "invokes claude plugin eval with validated flags and captures console log"
else
  fail "run-pass invocation failed: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

out="$(PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" RUNNER_TEMP="$TMP_ROOT/runner" \
  MAX_COST=5 LANE_API_KEY="" CLAUDE_CODE_OAUTH_TOKEN="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  DIR=/tmp/plugin TAGS="" CASE="" ABLATION=bad OUT="$TMP_ROOT/pass" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::ablation must be empty or none"* ]]; then
  ok "rejects unsupported ablation value"
else
  fail "bad ablation: rc=$rc out='$out'"
fi

mkdir -p "$TMP_ROOT/ep/pair"
printf 'partner\n' >"$TMP_ROOT/ep/pair.siblings"
rm -f "$args_file"
out="$(PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" RUNNER_TEMP="$TMP_ROOT/runner" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 LANE_API_KEY="" CLAUDE_CODE_OAUTH_TOKEN="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  DIR="$TMP_ROOT/ep/pair" TAGS="" CASE="" ABLATION="" OUT="$TMP_ROOT/pass" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$args_file")" == "plugin eval $TMP_ROOT/ep --eval-dir pair/evals-deterministic "* ]] &&
  grep -qF -- '--ablation none' "$args_file" && [[ "$out" == *"::notice::pair loads a sibling plugin"* ]]; then
  ok "a pass whose suite lists a sibling plugin runs from the copies' parent with --ablation none"
else
  fail "sibling pass: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

test_harness::report
