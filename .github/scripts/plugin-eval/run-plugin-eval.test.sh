#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/run-plugin-eval.sh .github/workflows/pr-run-plugin-evals-leg.yml plugins/evals/skills/plugin-eval/scripts/model_id.py
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/run-plugin-eval.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

BIN="$TMP_ROOT/bin"
mkdir -p "$BIN" "$TMP_ROOT/home"
cat >"$BIN/claude" <<'SH'
#!/usr/bin/env bash
printf '%s %s\n' "$1" "${ANTHROPIC_API_KEY:-none} ${CLAUDE_CODE_OAUTH_TOKEN:-none}" >>"$CAPTURED_ARGS.credentials"
if [[ "$1" == -p ]]; then
  echo '{"type":"system","subtype":"init","model":"claude-opus-5-6"}'
  exit 0
fi
printf '%s\n' "$*" >"$CAPTURED_ARGS"
echo "suite output"
exit 0
SH
chmod +x "$BIN/claude"

args_file="$TMP_ROOT/args"
out_dir="$TMP_ROOT/eval-results"
out="$(PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 DISPATCH=false EFFORT="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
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
  MAX_COST=5 DISPATCH=true EFFORT="" EVAL_MODEL=claude-sonnet-5-5 EVAL_JUDGE_MODEL=claude-sonnet-5-5 \
  RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false ABLATION=with-without \
  SUITES="$(printf 'plugins/demo\tevals\n')" OUT="$out_dir" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -qF -- '--ablation with-without' "$args_file"; then
  ok "passes explicit --ablation with-without when requested"
else
  fail "explicit ablation failed: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

run_dispatch() {
  PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" CAPTURED_ARGS="$args_file" \
    MAX_COST=5 DISPATCH=true EFFORT="" EVAL_MODEL=claude-sonnet-5-5 EVAL_JUDGE_MODEL=claude-sonnet-5-5 \
    RUNS=3 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false \
    SUITES="$(printf 'plugins/demo\tevals\n')" OUT="$out_dir" "$@" bash "$SCRIPT" 2>&1
}

rm -f "$args_file"
out="$(run_dispatch env JUDGE_MODEL=claude-opus-5-5)"
rc=$?
if [[ $rc -eq 0 ]] && grep -qF -- '--judge-model claude-opus-5-5 ' "$args_file" && grep -qF -- '--model claude-sonnet-5-5 ' "$args_file" &&
  [[ "$(cat "$out_dir/demo/judge-model")" == claude-opus-5-5 ]]; then
  ok "a dispatched judge-model replaces EVAL_JUDGE_MODEL, is recorded beside the results, and leaves the agent model alone"
else
  fail "judge-model override: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

for judged in "opus true" "sonnet true" "haiku false"; do
  read -r tested warns <<<"$judged"
  rm -f "$args_file"
  out="$(run_dispatch env EVAL_MODEL="claude-$tested-1" JUDGE_MODEL="claude-${tested/haiku/opus}-0")"
  warned=false
  [[ "$out" != *"::warning::the judge claude-$tested-0 of plugins/demo is of the same family as the tested model claude-$tested-1"* ]] || warned=true
  if [[ $warned == "$warns" ]] && grep -qF -- "--judge-model claude-${tested/haiku/opus}-0 " "$args_file"; then
    ok "tested $tested, judge ${tested/haiku/opus}: the judge asked for is used, same-family warning $warns"
  else
    fail "tested $tested: out='$out' args='$(cat "$args_file" 2>/dev/null)'"
  fi
done

rm -f "$args_file"
out="$(run_dispatch env JUDGE_MODEL="")"
rc=$?
if [[ $rc -eq 0 ]] && grep -qF -- '--judge-model claude-sonnet-5-5 ' "$args_file"; then
  ok "an empty judge-model keeps EVAL_JUDGE_MODEL"
else
  fail "empty judge-model: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

rm -f "$args_file"
out="$(PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 DISPATCH=false EFFORT="" JUDGE_MODEL=claude-opus-5-5 CALIBRATE=true EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false \
  SUITES="$(printf 'plugins/demo\tevals-deterministic\n')" OUT="$out_dir" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 ]] && grep -qF -- '--judge-model haiku ' "$args_file" && ! grep -qF -- '--threshold' "$args_file"; then
  ok "a pull request run ignores the dispatch judge-model and calibrate inputs"
else
  fail "workflow_run lock: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

rm -f "$args_file"
out="$(run_dispatch env CALIBRATE=true JUDGE_MODEL=claude-opus-5-5 CASE="capital-*" TAGS="smoke")"
rc=$?
args="$(cat "$args_file" 2>/dev/null)"
if [[ $rc -eq 0 && " $args " == *" --threshold 0 "* && " $args " == *" --ablation none "* && " $args " == *" --runs 3 "* &&
  " $args " == *" --judge-model claude-opus-5-5 "* && " $args " == *" --keep-temp "* &&
  " $args " != *" --case "* && " $args " != *" --tag "* ]]; then
  ok "calibrate mode runs the generated suite at threshold 0 with no ablation and no source case or tag filter"
else
  fail "calibrate args: rc=$rc out='$out' args='$args'"
fi

rm -f "$args_file"
out="$(run_dispatch env CALIBRATE=true ABLATION=with-without)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::calibrate mode runs --ablation none"* && ! -e "$args_file" ]]; then
  ok "calibrate mode refuses the with-without ablation"
else
  fail "calibrate with-without: rc=$rc out='$out'"
fi

suite_plugin="$TMP_ROOT/suites/judged"
plain_plugin="$TMP_ROOT/suites/plain"
mkdir -p "$suite_plugin/evals" "$plain_plugin/evals"
printf 'claude-opus-5-5\n' >"$suite_plugin/evals/judge-model"
run_suites() {
  PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" CAPTURED_ARGS="$args_file" \
    MAX_COST=5 EFFORT="" EVAL_MODEL=claude-sonnet-5-5 EVAL_JUDGE_MODEL=claude-haiku-5-5 \
    RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false OUT="$out_dir" "$@" bash "$SCRIPT" 2>&1
}

for dispatch in false true; do
  rm -f "$args_file"
  out="$(run_suites env DISPATCH="$dispatch" SUITES="$(printf '%s\tevals\n' "$suite_plugin")")"
  rc=$?
  if [[ $rc -eq 0 ]] && grep -qF -- '--judge-model claude-opus-5-5 ' "$args_file" &&
    [[ "$(cat "$out_dir/judged/judge-model")" == claude-opus-5-5 ]]; then
    ok "a suite's judge-model file replaces EVAL_JUDGE_MODEL on a run with dispatch=$dispatch"
  else
    fail "suite judge-model file, dispatch=$dispatch: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
  fi
done

rm -f "$args_file"
out="$(run_suites env DISPATCH=true JUDGE_MODEL=claude-sonnet-5-5 SUITES="$(printf '%s\tevals\n' "$suite_plugin")")"
rc=$?
if [[ $rc -eq 0 ]] && grep -qF -- '--judge-model claude-sonnet-5-5 ' "$args_file" &&
  [[ "$(cat "$out_dir/judged/judge-model")" == claude-sonnet-5-5 ]]; then
  ok "a dispatched judge-model overrides the suite's judge-model file"
else
  fail "dispatch over suite file: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

rm -f "$args_file"
out="$(run_suites env DISPATCH=false SUITES="$(printf '%s\tevals\n' "$plain_plugin")")"
rc=$?
if [[ $rc -eq 0 ]] && grep -qF -- '--judge-model claude-haiku-5-5 ' "$args_file" &&
  [[ "$(cat "$out_dir/plain/judge-model")" == claude-haiku-5-5 ]]; then
  ok "a suite with no judge-model file keeps EVAL_JUDGE_MODEL"
else
  fail "no suite file: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

rm -f "$out_dir/judged/judge-model" "$out_dir/plain/judge-model"
out="$(run_suites env DISPATCH=false SUITES="$(printf '%s\tevals\n%s\tevals\n' "$suite_plugin" "$plain_plugin")")"
if [[ "$(cat "$out_dir/judged/judge-model")" == claude-opus-5-5 && "$(cat "$out_dir/plain/judge-model")" == claude-haiku-5-5 ]]; then
  ok "each suite in one run gets its own judge"
else
  fail "per-suite judge: out='$out' judged='$(cat "$out_dir/judged/judge-model" 2>/dev/null)' plain='$(cat "$out_dir/plain/judge-model" 2>/dev/null)'"
fi

printf 'opus\n' >"$suite_plugin/evals/judge-model"
out="$(run_suites env DISPATCH=false SUITES="$(printf '%s\tevals\n' "$suite_plugin")")"
if [[ "$(cat "$out_dir/judged/judge-model")" == claude-opus-5-6 ]] && grep -qF -- '--judge-model claude-opus-5-6 ' "$args_file"; then
  ok "a family name in a suite's judge-model file becomes a full ID"
else
  fail "family in judge-model file: out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

rm -f "$args_file.credentials"
run_suites env DISPATCH=false LANE_API_KEY=sk-key CLAUDE_CODE_OAUTH_TOKEN=token SUITES="$(printf '%s\tevals\n' "$suite_plugin")" >/dev/null
if [[ "$(cat "$args_file.credentials")" == $'-p none none\nplugin sk-key token' ]]; then
  ok "the lookup of a suite's judge gets no credential, and the suite run keeps both"
else
  fail "credentials per call: '$(cat "$args_file.credentials" 2>/dev/null)'"
fi

printf 'claude-3-5-sonnet-latest\n' >"$suite_plugin/evals/judge-model"
rm -f "$args_file" "$out_dir/plain/exit-code"
out="$(run_suites env DISPATCH=false SUITES="$(printf '%s\tevals\n%s\tevals\n' "$plain_plugin" "$suite_plugin")")"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::model_id: 'claude-3-5-sonnet-latest' is not a full model ID"* && ! -e "$args_file" && ! -e "$out_dir/plain/exit-code" ]]; then
  ok "a bad judge-model file in the last suite stops the run before the first suite"
else
  fail "bad judge in the last suite: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

for bad in "-flag" "claude opus" "a/b" ""; do
  printf '%s\n' "$bad" >"$suite_plugin/evals/judge-model"
  rm -f "$args_file"
  out="$(run_suites env DISPATCH=false SUITES="$(printf '%s\tevals\n' "$suite_plugin")")"
  rc=$?
  if [[ $rc -ne 0 && "$out" == *"::error::model_id: '$bad' is not a full model ID"* && ! -e "$args_file" ]]; then
    ok "rejects a suite judge-model file holding '$bad' before the suite runs"
  else
    fail "bad suite judge-model '$bad': rc=$rc out='$out'"
  fi
done

out="$(HOME="$TMP_ROOT/home" MAX_COST=5 DISPATCH=true EFFORT="" EVAL_MODEL=claude-sonnet-5-5 EVAL_JUDGE_MODEL=claude-sonnet-5-5 \
  RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false ABLATION=invalid SUITES="" OUT="$TMP_ROOT/out" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::ablation must be none or with-without"* ]]; then
  ok "rejects unsupported ablation value"
else
  fail "bad ablation: rc=$rc out='$out'"
fi

mkdir -p "$TMP_ROOT/ep/pair"
printf 'partner\n' >"$TMP_ROOT/ep/pair.siblings"
rm -f "$args_file"
out="$(PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 DISPATCH=true EFFORT="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  RUNS=1 ALLOW_TOOLS="" TAGS="" CASE=solo CASES="" REAL_SERVERS=false ABLATION=with-without \
  SUITES="$(printf '%s\tevals\n' "$TMP_ROOT/ep/pair")" OUT="$out_dir" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$args_file")" == "plugin eval $TMP_ROOT/ep --eval-dir pair/evals --output-dir $out_dir/pair "* ]] &&
  grep -qF -- '--case solo --ablation none' "$args_file" && ! grep -qF -- 'with-without' "$args_file" &&
  [[ "$out" == *"::notice::a case in pair/evals loads a sibling plugin, so the whole run, case and tag filters included, goes from $TMP_ROOT/ep with --ablation none"* &&
    -f "$out_dir/pair/exit-code" ]]; then
  ok "a suite listing a sibling plugin runs from the copies' parent with --eval-dir <plugin>/<eval dir> and no ablation, and says a case filter keeps it so"
else
  fail "sibling suite: rc=$rc out='$out' args='$(cat "$args_file" 2>/dev/null)'"
fi

for mode in true:true:yes true:false:no false:true:no; do
  IFS=: read -r dispatch probes want <<<"$mode"
  rm -f "$args_file"
  out="$(run_dispatch env DISPATCH="$dispatch" PROBES="$probes" CASE="demo-*")"
  rc=$?
  got=no
  if grep -qF -- '--disallow-tools' "$args_file"; then got=partly; fi
  if grep -qF -- '--disallow-tools Read Glob Grep Agent --case demo-*' "$args_file"; then got=yes; fi
  if [[ $rc -eq 0 && "$got" == "$want" ]]; then
    ok "dispatch=$dispatch probes=$probes removes the search and subagent tools: $want"
  else
    fail "probes tools, $mode: rc=$rc got=$got out='$out' args='$(cat "$args_file" 2>/dev/null)'"
  fi
done

rm -f "$args_file"
out="$(run_dispatch env PROBES=true MAX_COST=13)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::max-cost-usd must be a whole number from 1 to 12"* && ! -e "$args_file" ]]; then
  ok "a probes run keeps the cost ceiling"
else
  fail "probes max-cost: rc=$rc out='$out'"
fi

rm -f "$out_dir/demo/effort"
out="$(env -u CLAUDE_CODE_EFFORT_LEVEL PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 DISPATCH=true EFFORT="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false \
  SUITES="$(printf 'plugins/demo\tevals\n')" OUT="$out_dir" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$out_dir/demo/effort" 2>/dev/null)" == "unset" ]]; then
  ok "records effort=unset when neither EFFORT nor CLAUDE_CODE_EFFORT_LEVEL is set"
else
  fail "unset effort recording: rc=$rc effort='$(cat "$out_dir/demo/effort" 2>/dev/null)' out='$out'"
fi

rm -f "$out_dir/demo/effort"
out="$(env CLAUDE_CODE_EFFORT_LEVEL=medium PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 DISPATCH=true EFFORT="" EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false \
  SUITES="$(printf 'plugins/demo\tevals\n')" OUT="$out_dir" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$out_dir/demo/effort" 2>/dev/null)" == "medium" ]]; then
  ok "records CLAUDE_CODE_EFFORT_LEVEL when EFFORT is empty"
else
  fail "env effort recording: rc=$rc effort='$(cat "$out_dir/demo/effort" 2>/dev/null)' out='$out'"
fi

rm -f "$out_dir/demo/effort"
out="$(env -u CLAUDE_CODE_EFFORT_LEVEL PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 DISPATCH=true EFFORT=high EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false \
  SUITES="$(printf 'plugins/demo\tevals\n')" OUT="$out_dir" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$out_dir/demo/effort" 2>/dev/null)" == "high" ]]; then
  ok "records dispatched EFFORT beside results"
else
  fail "dispatched effort recording: rc=$rc effort='$(cat "$out_dir/demo/effort" 2>/dev/null)' out='$out'"
fi

rm -f "$out_dir/demo/effort"
out="$(env -u CLAUDE_CODE_EFFORT_LEVEL PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" CAPTURED_ARGS="$args_file" \
  MAX_COST=5 DISPATCH=false EFFORT=high EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku \
  RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" REAL_SERVERS=false \
  SUITES="$(printf 'plugins/demo\tevals-deterministic\n')" OUT="$out_dir" bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$(cat "$out_dir/demo/effort" 2>/dev/null)" == "unset" ]]; then
  ok "records effort=unset on PR runs even if EFFORT is passed"
else
  fail "PR effort recording: rc=$rc effort='$(cat "$out_dir/demo/effort" 2>/dev/null)' out='$out'"
fi

test_harness::report
