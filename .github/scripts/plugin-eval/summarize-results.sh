#!/usr/bin/env bash
set -euo pipefail

SUITES="${SUITES:-}"
OUT="${OUT:-}"
REDACT="${REDACT:-}"
DISPATCHED="${DISPATCHED:-}"
ADVISORY="${ADVISORY:-}"
RUNS="${RUNS:-}"
GITHUB_STEP_SUMMARY="${GITHUB_STEP_SUMMARY:-}"

failed=0
verdict_failed=0
redact=()
if [[ -n "$REDACT" ]]; then redact=("$REDACT"); fi
while IFS=$'\t' read -r dir _; do
  [[ -n "$dir" ]] || continue
  name=$(basename "$dir")
  plugin="$name"
  if [[ -s "$dir.name" ]]; then plugin=$(<"$dir.name"); fi
  results="$OUT/$name/results.json"
  if [[ ! -f "$results" ]]; then
    why=$(cat "$OUT/$name/exit-code" 2>/dev/null || echo "the run did not start")
    printf '### Plugin eval: %s\n\nNo result was written (%s).\n\nResult: NOT COMPARABLE\n\n' \
      "$plugin" "$why" >>"$GITHUB_STEP_SUMMARY"
    echo "::error title=Plugin eval did not run%3A ${plugin//[$'\r\n%:,']/_}::No result was written (${why//[$'\r\n%']/ })."
    failed=1
    verdict_failed=1
    continue
  fi
  summary="$OUT/$name/summary.md"
  annotation="$OUT/$name/annotation.txt"
  summarize_rc=0
  advisory_fail=false
  node .base/.github/scripts/plugin-eval/summarize.mjs "$results" --plugin "$plugin" "${redact[@]}" --annotation "$annotation" >"$summary" || summarize_rc=$?
  if [[ "$summarize_rc" -ne 0 ]]; then
    verdict_failed=1
    if [[ "$DISPATCHED" == true ]] && [[ "$ADVISORY" == true ]] && [[ "$summarize_rc" -eq 1 ]] && grep -qx 'Result: FAIL' "$summary"; then advisory_fail=true; else failed=1; fi
  fi
  if [[ "$DISPATCHED" == true ]]; then
    validity=$(python3 .base/plugins/evals/skills/plugin-eval/scripts/run-validity.py "$results" --runs "$RUNS" --scaffolded --own-copy-search-warns --count-unread-denials) || true
    bash_ran=$(printf '%s\n' "$validity" | tail -n 2 | head -n 1 | grep -xE 'bash ran: (n/a|[a-z-]+ (n/a|[0-9]+ of [0-9]+)(, [a-z-]+ (n/a|[0-9]+ of [0-9]+))*(, unknown [0-9]+)?)(, absent tool [0-9]+)?' || true)
    verdict=$(printf '%s\n' "$validity" | tail -n 1)
    printf '%s\n' ${bash_ran:+"$bash_ran"} "$verdict" >"$OUT/$name/validity.txt"
    python3 .base/plugins/evals/skills/plugin-eval/scripts/noise-report.py "$results" >"$OUT/$name/noise.txt" 2>&1 || true
    node .base/.github/scripts/plugin-eval/last-messages.mjs "$results" "$OUT/$name/last-messages.jsonl" ||
      echo "::warning::last-messages.mjs could not read the $plugin result, so the artifact carries no replies for it"
    printf '\nValidity: %s\n' "$verdict" >>"$summary"
    if [[ -n "$bash_ran" ]]; then printf '\n%s\n' "$bash_ran" >>"$summary"; fi
  fi
  cat "$summary" >>"$GITHUB_STEP_SUMMARY"
  echo >>"$GITHUB_STEP_SUMMARY"
  token=$(openssl rand -hex 16)
  echo "::stop-commands::$token"
  cat "$summary"
  echo "::$token::"
  if [[ -s "$annotation" ]]; then
    line="$(head -n 1 "$annotation")"
    if [[ "$advisory_fail" == true ]]; then printf '%s\n' "${line/#::error /::warning }"; else printf '%s\n' "$line"; fi
  elif [[ ! -e "$annotation" ]]; then
    echo "::error title=Plugin eval did not run%3A ${plugin//[$'\r\n%:,']/_}::The result could not be read."
  fi
done <<<"$SUITES"
if [[ "$verdict_failed" -ne 0 && -n "${RUNNER_TEMP:-}" ]]; then
  mkdir -p "$RUNNER_TEMP"
  printf 'eval-verdict\n' >"$RUNNER_TEMP/eval-verdict-failed"
fi
exit "$failed"
