#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/score-calibration.sh .github/workflows/pr-run-plugin-evals-leg.yml
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/score-calibration.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

WORK="$TMP_ROOT/work"
ENGINE_DIR="$WORK/.base/plugins/evals/skills/plugin-eval/scripts"
mkdir -p "$ENGINE_DIR" "$TMP_ROOT/out/demo"
cat >"$ENGINE_DIR/calibrate-judge.py" <<'PY'
import os, sys
print("argv: " + " ".join(sys.argv[1:]))
print("::error::injected")
print("names-paris: agreement 3 of 4")
sys.exit(int(os.environ["SCORE_EXIT"]))
PY
printf '{}\n' >"$TMP_ROOT/out/demo/results.json"
suites="$TMP_ROOT/calibrate/demo"$'\t'evals

score() {
  : >"$TMP_ROOT/summary.md"
  (cd "$WORK" && SUITES="$suites" OUT="$TMP_ROOT/out" \
    GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" "$@" bash "$SCRIPT" 2>&1)
}

printf '%s\n' claude-opus-5-5 >"$TMP_ROOT/out/demo/judge-model"
out="$(score env SCORE_EXIT=0 ADVISORY=false)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"::notice title=Judge calibrated%3A demo::"*"judge claude-opus-5-5"* ]] &&
  grep -qxF "argv: score --manifest $TMP_ROOT/calibrate/demo/manifest.json $TMP_ROOT/out/demo/results.json" "$TMP_ROOT/out/demo/calibration.txt" &&
  grep -qF '### Judge calibration: demo (judge claude-opus-5-5)' "$TMP_ROOT/summary.md" &&
  grep -qF 'names-paris: agreement 3 of 4' "$TMP_ROOT/summary.md"; then
  ok "scores the run against the build manifest and writes the report to calibration.txt and the job summary"
else
  fail "passing score: rc=$rc out='$out' summary='$(cat "$TMP_ROOT/summary.md")'"
fi

if [[ "$out" == *"::stop-commands::"*"::error::injected"* ]]; then
  ok "prints the report with workflow commands stopped"
else
  fail "report not fenced: out='$out'"
fi

printf '%s\n' claude-sonnet-5-5 >"$TMP_ROOT/out/demo/judge-model"
rt_adv="$TMP_ROOT/rt-adv"
mkdir -p "$rt_adv"
out="$(score env SCORE_EXIT=1 ADVISORY=true RUNNER_TEMP="$rt_adv")"
rc=$?
if [[ $rc -eq 0 && "$out" == *"::warning title=Judge not calibrated%3A demo::"*"judge claude-sonnet-5-5"* ]] &&
  [[ "$(cat "$rt_adv/eval-verdict-failed" 2>/dev/null)" == "calibration-verdict" ]]; then
  ok "an advisory run warns on a grader under 90%, names the judge, and records the verdict failure marker"
else
  fail "advisory FAIL: rc=$rc out='$out' marker='$(cat "$rt_adv/eval-verdict-failed" 2>/dev/null || true)'"
fi

rt_non_adv="$TMP_ROOT/rt-non-adv"
mkdir -p "$rt_non_adv"
out="$(score env SCORE_EXIT=1 ADVISORY=false RUNNER_TEMP="$rt_non_adv")"
rc=$?
if [[ $rc -eq 1 && "$out" == *"::error title=Judge not calibrated%3A demo::"* ]] &&
  [[ "$(cat "$rt_non_adv/eval-verdict-failed" 2>/dev/null)" == "calibration-verdict" ]]; then
  ok "a non-advisory run fails on a grader under 90% and records the verdict failure marker"
else
  fail "non-advisory FAIL: rc=$rc out='$out'"
fi

out="$(score env SCORE_EXIT=2 ADVISORY=true)"
rc=$?
if [[ $rc -eq 1 && "$out" == *"::error title=Judge not calibrated%3A demo::calibrate-judge.py score exited 2"* ]]; then
  ok "an unreadable input fails even an advisory run"
else
  fail "usage error: rc=$rc out='$out'"
fi

printf '%s\n' 'bad judge::x' >"$TMP_ROOT/out/demo/judge-model"
out="$(score env SCORE_EXIT=0 ADVISORY=false)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"under judge (unknown)"* ]] && grep -qF '### Judge calibration: demo (judge (unknown))' "$TMP_ROOT/summary.md"; then
  ok "a recorded judge that is not a model ID is labeled (unknown), never echoed"
else
  fail "unsafe judge label: rc=$rc out='$out'"
fi

rm -f "$TMP_ROOT/out/demo/results.json"
out="$(score env SCORE_EXIT=0 ADVISORY=true)"
rc=$?
if [[ $rc -eq 1 && "$out" == *"::error title=Judge not calibrated%3A demo::"* ]] &&
  grep -qF 'no results.json was written' "$TMP_ROOT/out/demo/calibration.txt"; then
  ok "a run that wrote no result fails with nothing scored"
else
  fail "missing results: rc=$rc out='$out'"
fi

BIN="$TMP_ROOT/bin"
mkdir -p "$BIN" "$TMP_ROOT/home" "$TMP_ROOT/producer-out"
cat >"$BIN/claude" <<'SH'
#!/usr/bin/env bash
while (($# > 0)); do
  if [[ "$1" == "--json" ]]; then
    printf '{}\n' >"$2"
    shift 2
  else
    shift
  fi
done
exit 0
SH
chmod +x "$BIN/claude"

prod_out="$(env -u CLAUDE_CODE_EFFORT_LEVEL PATH="$BIN:$PATH" HOME="$TMP_ROOT/home" \
  MAX_COST=5 DISPATCH=true MODEL="" EFFORT=high JUDGE_MODEL=claude-opus-5-5 CALIBRATE=true \
  EVAL_MODEL=sonnet EVAL_JUDGE_MODEL=haiku RUNS=1 ALLOW_TOOLS="" TAGS="" CASE="" CASES="" \
  REAL_SERVERS=false SUITES="$suites" OUT="$TMP_ROOT/producer-out" \
  bash "$ROOT/.github/scripts/plugin-eval/run-plugin-eval.sh" 2>&1)"
prod_rc=$?
: >"$TMP_ROOT/summary.md"
out="$(cd "$WORK" && SUITES="$suites" OUT="$TMP_ROOT/producer-out" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" SCORE_EXIT=0 ADVISORY=false bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $prod_rc -eq 0 && $rc -eq 0 && "$out" == *"::notice title=Judge calibrated%3A demo::"*"under judge claude-opus-5-5 (effort high)"* ]] &&
  grep -qF '### Judge calibration: demo (judge claude-opus-5-5, effort high)' "$TMP_ROOT/summary.md"; then
  ok "includes effort recorded by run-plugin-eval.sh in calibration summary and notice"
else
  fail "recorded effort in score-calibration: prod_rc=$prod_rc rc=$rc out='$out' prod_out='$prod_out' summary='$(cat "$TMP_ROOT/summary.md")'"
fi

printf '%s\n' 'bad::effort' >"$TMP_ROOT/producer-out/demo/effort"
: >"$TMP_ROOT/summary.md"
out="$(cd "$WORK" && SUITES="$suites" OUT="$TMP_ROOT/producer-out" \
  GITHUB_STEP_SUMMARY="$TMP_ROOT/summary.md" SCORE_EXIT=0 ADVISORY=false bash "$SCRIPT" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"under judge claude-opus-5-5 (effort (unknown))"* ]] &&
  grep -qF '### Judge calibration: demo (judge claude-opus-5-5, effort (unknown))' "$TMP_ROOT/summary.md"; then
  ok "an unrecognized effort file value is labeled (unknown), never echoed"
else
  fail "unsafe effort label: rc=$rc out='$out' summary='$(cat "$TMP_ROOT/summary.md")'"
fi

test_harness::report
