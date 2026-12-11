#!/usr/bin/env bash
set -euo pipefail

SUITES="${SUITES:-}"
OUT="${OUT:-}"
JUDGE_MODEL="${JUDGE_MODEL:-}"
EVAL_JUDGE_MODEL="${EVAL_JUDGE_MODEL:-}"
ADVISORY="${ADVISORY:-}"
GITHUB_STEP_SUMMARY="${GITHUB_STEP_SUMMARY:-/dev/null}"

judge="${JUDGE_MODEL:-$EVAL_JUDGE_MODEL}"
if ! [[ $judge =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]]; then judge="(invalid judge-model)"; fi
failed=0
while IFS=$'\t' read -r dir _; do
  [[ -n "$dir" ]] || continue
  name=$(basename "$dir")
  results="$OUT/$name/results.json"
  report="$OUT/$name/calibration.txt"
  mkdir -p "$OUT/$name"
  status=0
  if [[ -f "$results" ]]; then
    python3 .base/plugins/evals/skills/plugin-eval/scripts/calibrate-judge.py score \
      --manifest "$dir/manifest.json" "$results" >"$report" 2>&1 || status=$?
  else
    echo "no results.json was written, so nothing was scored" >"$report"
    status=2
  fi
  {
    printf '### Judge calibration: %s (judge %s)\n\n```text\n' "$name" "$judge"
    cat "$report"
    printf '```\n\n'
  } >>"$GITHUB_STEP_SUMMARY"
  token=$(openssl rand -hex 16)
  echo "::stop-commands::$token"
  cat "$report"
  echo "::$token::"
  if [[ "$status" -eq 0 ]]; then
    echo "::notice title=Judge calibrated%3A ${name//[$'\r\n%:,']/_}::every llm grader agreed with its labels on at least 90% of judged runs under judge $judge"
  elif [[ "$status" -eq 1 && "$ADVISORY" == true ]]; then
    echo "::warning title=Judge not calibrated%3A ${name//[$'\r\n%:,']/_}::a grader is under 90% agreement or has no judged run under judge $judge; see calibration.txt"
  else
    echo "::error title=Judge not calibrated%3A ${name//[$'\r\n%:,']/_}::calibrate-judge.py score exited $status under judge $judge; see calibration.txt"
    failed=1
  fi
done <<<"$SUITES"
exit "$failed"
