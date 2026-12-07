#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/run-plugin-eval.sh .github/workflows/pr-run-plugin-evals-leg.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/run-plugin-eval.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

out="$(HOME="$TMP_ROOT/home" MAX_COST=5 DISPATCH=true MODEL="-bad" EFFORT="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false SUITES="" OUT="$TMP_ROOT/out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::model must be a model ID or alias"* ]]; then
  ok "rejects model starting with a dash"
else
  fail "bad model: rc=$rc out='$out'"
fi

BIN="$TMP_ROOT/bin"
mkdir -p "$BIN" "$TMP_ROOT/home"
cat >"$BIN/claude" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$CAPTURED_ARGS"
echo "suite output"
exit 0
SH
chmod +x "$BIN/claude"

args_file="$TMP_ROOT/args"
out_dir="$TMP_ROOT/eval-results"
out="$(PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 DISPATCH=false MODEL="" EFFORT="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false \
  SUITES="$(printf 'plugins/demo\tevals-deterministic\n')" OUT="$out_dir" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$out_dir/demo/exit-code")" == "exit 0" && "$(cat "$out_dir/demo/console.log")" == "suite output" ]]; then
  ok "redirects PR eval console output to file and records exit code"
else
  fail "PR run-plugin-eval failed: rc=$rc out='$out'"
fi

test_harness::report
