#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/run-pass.sh .github/workflows/pr-run-plugin-evals-leg.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/run-pass.sh"

# shellcheck source=scripts/lib/test-harness.sh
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
for mode in true:yes:ep:pair/evals-deterministic true:no:ep/pair:evals-deterministic false:yes:ep/pair:evals-deterministic; do
  IFS=: read -r probes siblings target suite <<<"$mode"
  rm -f "$TMP_ROOT/ep/pair.siblings" "$args_file"
  if [[ "$siblings" == yes ]]; then printf 'partner\n' >"$TMP_ROOT/ep/pair.siblings"; fi
  out="$(PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" RUNNER_TEMP="$TMP_ROOT/runner" CAPTURED_ARGS="$args_file" \
    MAX_COST=5 LANE_API_KEY=sk-key CLAUDE_CODE_OAUTH_TOKEN="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
    DIR="$TMP_ROOT/ep/pair" TAGS="" CASE="" ABLATION=none OUT="$TMP_ROOT/pass" PROBES="$probes" bash "$SCRIPT" 2>&1)"
  want="plugin eval $TMP_ROOT/$target --eval-dir $suite --output-dir $TMP_ROOT/pass/run --json $TMP_ROOT/pass/results.json --trust-plugin --no-publish --model sonnet --judge-model haiku --max-cost-usd 5 --runs 3 --scaffold --keep-temp --ablation none"
  if [[ "$probes" == true ]]; then want+=" --disallow-tools Read Glob Grep Agent"; fi
  if [[ "$(cat "$args_file" 2>/dev/null)" == "$want" ]]; then
    ok "probes=$probes with siblings=$siblings runs $suite from $target"
  else
    fail "pass target, $mode: out='$out' args='$(cat "$args_file" 2>/dev/null)'"
  fi
done

for given in :3 1:3 3:3 4:3 5:5; do
  RUNS="${given%:*}" PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" RUNNER_TEMP="$TMP_ROOT/runner" CAPTURED_ARGS="$args_file" \
    MAX_COST=5 LANE_API_KEY=sk-key CLAUDE_CODE_OAUTH_TOKEN="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
    DIR=/tmp/plugin TAGS="" CASE="" ABLATION=none OUT="$TMP_ROOT/pass" bash "$SCRIPT" >/dev/null 2>&1
  if grep -qF -- "--runs ${given#*:} " "$args_file"; then
    ok "RUNS='${given%:*}' runs each case ${given#*:} times"
  else
    fail "RUNS='${given%:*}': args='$(cat "$args_file" 2>/dev/null)'"
  fi
done

rm -f "$TMP_ROOT/pass/effort"
out="$(env -u CLAUDE_CODE_EFFORT_LEVEL PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" RUNNER_TEMP="$TMP_ROOT/runner" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 LANE_API_KEY=sk-key CLAUDE_CODE_OAUTH_TOKEN="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  DIR=/tmp/plugin TAGS="" CASE="" ABLATION=none OUT="$TMP_ROOT/pass" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$TMP_ROOT/pass/effort" 2>/dev/null)" == "unset" ]]; then
  ok "records effort=unset in pass output dir when CLAUDE_CODE_EFFORT_LEVEL is unset"
else
  fail "pass unset effort: rc=$rc effort='$(cat "$TMP_ROOT/pass/effort" 2>/dev/null)' out='$out'"
fi

rm -f "$TMP_ROOT/pass/effort"
out="$(env CLAUDE_CODE_EFFORT_LEVEL=high PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" RUNNER_TEMP="$TMP_ROOT/runner" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 LANE_API_KEY=sk-key CLAUDE_CODE_OAUTH_TOKEN="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  DIR=/tmp/plugin TAGS="" CASE="" ABLATION=none OUT="$TMP_ROOT/pass" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$TMP_ROOT/pass/effort" 2>/dev/null)" == "high" ]]; then
  ok "records CLAUDE_CODE_EFFORT_LEVEL in pass output dir"
else
  fail "pass env effort: rc=$rc effort='$(cat "$TMP_ROOT/pass/effort" 2>/dev/null)' out='$out'"
fi

test_harness::report
