#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit
# shellcheck source=/dev/null
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

[[ $# -gt 0 ]] || {
  echo "::error::usage: handoff-evidence.sh FACT... (allowed, posted, handed-off, stale, credit-stop)"
  exit 2
}
for fact in "$@"; do
  case $fact in allowed | posted | handed-off | stale | credit-stop) ;; *)
    echo "::error::unknown handoff fact: $fact"
    exit 2
    ;;
  esac
done
: "${GH_TOKEN:?}" "${GITHUB_REPOSITORY:?}" "${GITHUB_RUN_ID:?}" "${GITHUB_OUTPUT:?}" "${CALLS:?}"
read -r -a delays <<<"${HANDOFF_EVIDENCE_DELAYS-15 30 60 90 120}"
window=0
for cap in "${delays[@]}"; do window=$((window + cap)); done

max_failed=6
hold=""
if [[ $CALLS =~ ^fix-docs(-subscription)?$ ]]; then
  max_failed=3
  hold=1
  export API_BUDGET_HOLD=1
fi
max_reads=12

max_pages=20
declare -A page_etag=() page_jobs=() page_next=()

read_jobs() {
  local url="repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID/jobs?filter=latest&per_page=100"
  local out headers status body jobs pages=0 cond rc
  listing=""
  while [[ -n $url ]]; do
    pages=$((pages + 1))
    ((pages <= max_pages)) || return 1
    cond=()
    [[ -z ${page_etag[$url]:-} ]] || cond=(-H "If-None-Match: ${page_etag[$url]}")
    rc=0
    out=$(gh api -i "$url" "${cond[@]}") || rc=$?
    headers=$(awk '{ sub(/\r$/, "") } $0 == "" { exit } { print }' <<<"$out")
    status=$(awk 'NR == 1 { print $2 }' <<<"$headers")
    if [[ $status == 200 && $rc -eq 0 ]]; then
      body=$(awk 'seen { print; next } { line = $0; sub(/\r$/, "", line) } line == "" { seen = 1 }' <<<"$out")
      jobs=$(jq -nc 'input | .jobs[] | {name, conclusion, steps: [.steps[]? | {name, conclusion}]}' <<<"$body") || return 1
      page_jobs[$url]=$jobs
      page_etag[$url]=$(awk 'NR > 1 && tolower($0) ~ /^etag:/ { sub(/^[^:]*:[ \t]*/, ""); print; exit }' <<<"$headers")
      page_next[$url]=$(grep -i '^link:' <<<"$headers" | grep -o '<[^>]*>; *rel="next"' | sed 's/^<\([^>]*\)>.*/\1/') || page_next[$url]=""
    elif [[ $status == 304 && ${#cond[@]} -gt 0 ]]; then
      jobs=${page_jobs[$url]}
    else
      return 1
    fi
    listing+=${jobs:+$jobs$'\n'}
    url=${page_next[$url]}
  done
}

held_by() {
  declare -F api_budget_stop_until >/dev/null || return 0
  local until status
  until=$(api_budget_stop_until core)
  [[ -n $until ]] || return 0
  if status=$(api_budget_server_status core "$until"); then
    echo "GitHub answered HTTP $status with a Retry-After, so no call goes before $(api_budget_when "$until")"
  else
    echo "GitHub's core API rate limit holds until $(api_budget_when "$until")"
  fi
}
rate_guard=${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/rate-guard.mjs

reads=0
failed=0
waited=0
waited_out=""
while :; do
  reads=$((reads + 1))
  missing=""
  # shellcheck disable=SC2310 # false-positive: read_jobs returns 1 itself on every failed read
  if read_jobs; then
    if answers=$(jq -rs --arg calls "$CALLS" --arg facts "$*" -f "$SCRIPT_DIR/handoff-facts.jq" <<<"$listing"); then
      missing=$(grep -v $'\t\\(true\\|false\\)$' <<<"$answers" | cut -f2- | paste -sd ';' - || true)
    else
      missing="the jobs listing did not parse"
    fi
  else
    missing="the jobs read failed"
    failed=$((failed + 1))
    held=$(held_by)
    if [[ -n $held ]]; then
      missing+=": $held"
      if [[ -n ${API_BUDGET_WAIT_SECONDS:-} ]]; then
        if [[ -z $waited_out ]]; then
          guard_status=0
          node --input-type=module -e 'const { createRateLimitLatch } = await import(process.argv[1]); const latch = createRateLimitLatch(); if (!latch.waits(process.argv[2])) process.exit(3); await latch.waitOut(process.argv[2], "GET");' \
            "$(realpath "$rate_guard")" "/repos/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID/jobs" || guard_status=$?
          if ((guard_status == 0)); then
            waited_out=1
            if [[ -z $(held_by) ]]; then
              failed=$((failed - 1))
              continue
            fi
          elif ((guard_status != 3)); then
            echo "::error::handoff evidence could not run the rate guard" >&2
            exit 1
          fi
        fi
        stop=$(api_budget_stop_until core)
        ((${stop:-0} - $(date +%s) <= window - waited)) || break
      fi
    fi
  fi
  if [[ -z $missing ]]; then
    printf '%s\n' "${answers//$'\t'/=}" >>"${GITHUB_OUTPUT}"
    echo "handoff evidence: $(paste -sd ' ' - <<<"${answers//$'\t'/=}") ($reads read$([[ $reads -eq 1 ]] || echo s))"
    exit 0
  fi
  if ((reads <= ${#delays[@]})); then
    cap=${delays[reads - 1]}
  elif ((waited < window)); then
    cap=${delays[-1]}
  else
    break
  fi
  ((reads < max_reads && failed < max_failed)) || break
  delay=$(shuf -i "0-$cap" -n 1)
  echo "Read $reads: $missing; reading again in ${delay}s"
  sleep "$delay"
  waited=$((waited + delay))
done
if [[ ${HANDOFF_EVIDENCE_LAG:-} == notice && $missing == missing:* ]]; then
  echo "::notice::handoff evidence for ${CALLS} still missing after $reads reads: $missing; the outputs stay empty"
  exit 0
fi
if [[ -n $hold && $missing != missing:* ]]; then
  echo "::notice title=Handoff evidence hold::handoff evidence for ${CALLS} still missing after $reads reads: $missing; no fallback starts, and the next dispatcher tick sends the PR again"
  [[ -z ${LANE_HOLD_MARKER:-} ]] || { mkdir -p "${LANE_HOLD_MARKER%/*}" && printf '%s %s\n' "${LANE_HOLD_MARKER##*/}" "${GITHUB_RUN_ID:-}" >"$LANE_HOLD_MARKER"; } || true
  exit 0
fi
echo "::error::handoff evidence for ${CALLS} still missing after $reads reads: $missing"
exit 1
