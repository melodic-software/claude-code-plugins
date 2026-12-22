#!/usr/bin/env bash
set -euo pipefail

SUITES="${SUITES:-}"
OUT="${OUT:-}"
ADVISORY="${ADVISORY:-}"
GITHUB_STEP_SUMMARY="${GITHUB_STEP_SUMMARY:-/dev/null}"

failed=0
verdict_failed=0
while IFS=$'\t' read -r dir _; do
  [[ -n "$dir" ]] || continue
  name=$(basename "$dir")
  results="$OUT/$name/results.json"
  report="$OUT/$name/calibration.txt"
  mkdir -p "$OUT/$name"
  judge="(unknown)"
  if [[ -f "$OUT/$name/judge-model" ]]; then judge=$(<"$OUT/$name/judge-model"); fi
  [[ $judge =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]] || judge="(unknown)"
  effort=""
  if [[ -f "$OUT/$name/effort" ]]; then
    effort=$(<"$OUT/$name/effort")
    effort="${effort%$'\r'}"
    [[ $effort =~ ^(low|medium|high|xhigh|max|unset|default)$ ]] || effort="(unknown)"
  fi
  header_meta="judge $judge"
  effort_note=""
  if [[ -n "$effort" ]]; then
    header_meta="$header_meta, effort $effort"
    effort_note=" (effort $effort)"
  fi
  status=0
  if [[ -f "$results" ]]; then
    python3 .base/plugins/evals/skills/plugin-eval/scripts/calibrate-judge.py score \
      --manifest "$dir/manifest.json" "$results" >"$report" 2>&1 || status=$?
  else
    echo "no results.json was written, so nothing was scored" >"$report"
    status=2
  fi
  {
    printf '### Judge calibration: %s (%s)\n\n```text\n' "$name" "$header_meta"
    cat "$report"
    printf '```\n\n'
  } >>"$GITHUB_STEP_SUMMARY"
  token=$(openssl rand -hex 16)
  echo "::stop-commands::$token"
  cat "$report"
  echo "::$token::"
  if [[ "$status" -eq 0 ]]; then
    echo "::notice title=Judge calibrated%3A ${name//[$'\r\n%:,']/_}::every llm grader agreed with its labels on at least 90% of judged runs under judge $judge$effort_note"
  elif [[ "$status" -eq 1 && "$ADVISORY" == true ]]; then
    echo "::warning title=Judge not calibrated%3A ${name//[$'\r\n%:,']/_}::a grader is under 90% agreement or has no judged run under judge $judge$effort_note; see calibration.txt"
    verdict_failed=1
  else
    echo "::error title=Judge not calibrated%3A ${name//[$'\r\n%:,']/_}::calibrate-judge.py score exited $status under judge $judge$effort_note; see calibration.txt"
    failed=1
    verdict_failed=1
  fi
done <<<"$SUITES"
if [[ "$verdict_failed" -ne 0 && -n "${RUNNER_TEMP:-}" && ! -s "$RUNNER_TEMP/eval-verdict-failed" ]]; then
  mkdir -p "$RUNNER_TEMP"
  printf 'calibration-verdict\n' >"$RUNNER_TEMP/eval-verdict-failed"
fi
exit "$failed"
