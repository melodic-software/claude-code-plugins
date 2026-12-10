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
if [[ $rc -eq 0 && "$(cat "$out_dir/demo/exit-code")" == "exit 0" && "$(cat "$out_dir/demo/console.log")" == "suite output" ]] &&
  grep -qF -- '--ablation none' "$args_file"; then
  ok "redirects PR eval console output to file, records exit code, and defaults ablation to none"
else
  fail "PR run-plugin-eval failed: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

out="$(PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 DISPATCH=true MODEL="" EFFORT="" EVAL_MODEL=claude-sonnet-5-5 EVAL_JUDGE_MODEL=claude-sonnet-5-5 \
  RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false ABLATION=with-without \
  SUITES="$(printf 'plugins/demo\tevals\n')" OUT="$out_dir" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -qF -- '--ablation with-without' "$args_file"; then
  ok "passes explicit --ablation with-without when requested"
else
  fail "explicit ablation failed: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

out="$(HOME="$TMP_ROOT/home" MAX_COST=5 DISPATCH=true MODEL="" EFFORT="" EVAL_MODEL=claude-sonnet-5-5 EVAL_JUDGE_MODEL=claude-sonnet-5-5 \
  RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false ABLATION=invalid SUITES="" OUT="$TMP_ROOT/out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::ablation must be none or with-without"* ]]; then
  ok "rejects unsupported ablation value"
else
  fail "bad ablation: rc=$rc out='$out'"
fi

test_harness::report
