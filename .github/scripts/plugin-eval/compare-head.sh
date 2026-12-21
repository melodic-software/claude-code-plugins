#!/usr/bin/env bash
# Exit codes:
#   0  it stands
#   1  it does not, or it did not read
# REQUIRE_HOLD=true also requires either draft state or the do-not-merge label, so no lane merges the pull request while a compare run's arms run.
set -euo pipefail
: "${PR:=}" "${HEAD_SHA:=}" "${DEFAULT_BRANCH:=}" "${GITHUB_REPOSITORY:=}"
[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token
[[ $PR =~ ^[1-9][0-9]{0,9}$ && $HEAD_SHA =~ ^[0-9a-f]{40}$ ]] || {
  echo "::error::PR and HEAD_SHA must be a number and a full SHA"
  exit 1
}
max_wait=${MAX_WAIT_SECONDS:-180}
[[ $max_wait =~ ^[0-9]{1,5}$ ]] || {
  echo "::error::MAX_WAIT_SECONDS must be a non-negative integer"
  exit 1
}

resp=$(mktemp)
body=$(mktemp)
err=$(mktemp)
trap 'rm -f "$resp" "$body" "$err"' EXIT

parse_response() {
  awk '
    { sub(/\r$/, "") }
    NR == 1 && /^HTTP\/[0-9.]+ [0-9][0-9][0-9]/ { status = $2; next }
    NR == 1 { exit }
    {
      if ($0 == "") { body_line = NR + 1; exit }
      if (tolower($0) ~ /^(x-ratelimit-remaining|x-ratelimit-reset|retry-after):/) {
        k = tolower($0); sub(/:.*/, "", k)
        v = $0; sub(/^[^:]*:[ \t]*/, "", v)
        h[k] = v
      }
    }
    END {
      if (status != "") {
        printf "%s\t%s\t%s\t%s\t%s\n", status, (h["x-ratelimit-remaining"] == "" ? "-" : h["x-ratelimit-remaining"]),
          (h["x-ratelimit-reset"] == "" ? "-" : h["x-ratelimit-reset"]),
          (h["retry-after"] == "" ? "-" : h["retry-after"]),
          (body_line ? body_line : 0)
      }
    }
  ' "$1"
}

extract_body() {
  local src=$1 http_status=$2 body_line=$3 dst=$4
  if ((body_line > 0)); then
    tail -n +"$body_line" "$src" >"$dst"
  elif [[ -z $http_status ]]; then
    cat "$src" >"$dst"
  else
    : >"$dst"
  fi
}

is_rate_limit() {
  local http_status=$1 remaining=$2 retry_after=$3
  if [[ $http_status == 403 || $http_status == 429 ]]; then
    [[ $remaining == 0 || $retry_after =~ ^[0-9]+$ ]] && return 0
    grep -qiE 'rate limit|RATE_LIMITED|abuse detection|HTTP 429' "$body" && return 0
    grep -qiE 'rate limit|RATE_LIMITED|abuse detection|HTTP 429' "$err" && return 0
  fi
  if [[ -z $http_status ]] && grep -qE 'no call to it before|was not sent: GitHub' "$err"; then
    return 0
  fi
  return 1
}

reset_epoch_of() {
  local remaining=$1 rl_reset=$2 retry_after=$3 now=$4 epoch="" candidate="" fb_rc=1
  if [[ $retry_after =~ ^[0-9]+$ ]]; then
    epoch=$((now + 10#$retry_after))
  fi
  if [[ ($remaining == 0 || $remaining == -) && $rl_reset =~ ^[0-9]{1,12}$ ]]; then
    candidate=$((10#$rl_reset))
    if [[ -z $epoch ]] || ((candidate > epoch)); then
      epoch=$candidate
    fi
  fi
  if [[ -z $epoch ]] && declare -F api_budget_stop_until >/dev/null; then
    candidate=$(
      set -e
      api_budget_stop_until core
    )
    if [[ $candidate =~ ^[0-9]{1,12}$ ]]; then
      if declare -F api_budget_fallback >/dev/null; then
        set +e
        api_budget_fallback core "$candidate"
        fb_rc=$?
        set -e
      fi
      if [[ $fb_rc -ne 0 ]]; then
        epoch=$candidate
      fi
    fi
  fi
  printf '%s\n' "$epoch"
}

fields=""
rate_limit_retries=0
transient_retries=0
waited_seconds=0
while true; do
  : >"$resp"
  : >"$body"
  : >"$err"
  set +e
  gh api -i "repos/$GITHUB_REPOSITORY/pulls/$PR" >"$resp" 2>"$err"
  status=$?
  set -e

  meta=$(
    set -e
    parse_response "$resp"
  )
  http_status="" remaining="-" rl_reset="-" retry_after="-" body_line=0
  if [[ -n $meta ]]; then
    IFS=$'\t' read -r http_status remaining rl_reset retry_after body_line <<<"$meta"
  fi
  extract_body "$resp" "$http_status" "$body_line" "$body"

  if [[ $status -eq 0 && ($http_status == 2[0-9][0-9] || -z $http_status) ]]; then
    set +e
    fields=$(jq -r '[.state, .head.repo.full_name, .base.ref, .head.sha, (((.draft // false) == true) or any(.labels[]?; .name == "do-not-merge") | tostring)] | @tsv' "$body" 2>>"$err")
    jq_status=$?
    set -e
    if [[ $jq_status -eq 0 && -n $fields ]]; then
      break
    fi
  fi

  set +e
  is_rate_limit "$http_status" "$remaining" "$retry_after"
  rate_limited=$?
  set -e
  if [[ $rate_limited -eq 0 ]]; then
    now=$(date +%s)
    reset_epoch=$(
      set -e
      reset_epoch_of "$remaining" "$rl_reset" "$retry_after" "$now"
    )
    if [[ -z $reset_epoch ]]; then
      cat "$err" >&2
      echo "::error::pull request #$PR head read hit GitHub's rate limit with no reset time header"
      exit 1
    fi
    reset_iso=$(jq -rn --argjson t "$reset_epoch" '$t | todate')
    if ((rate_limit_retries >= 1)); then
      cat "$err" >&2
      echo "::error::pull request #$PR head read still hit GitHub's rate limit after waiting; resets at $reset_iso"
      exit 1
    fi
    wait_seconds=$((reset_epoch - now + 1))
    ((wait_seconds >= 1)) || wait_seconds=1
    if ((waited_seconds + wait_seconds > max_wait)); then
      cat "$err" >&2
      echo "::error::pull request #$PR head read hit GitHub's rate limit; resets at $reset_iso (in ${wait_seconds}s, exceeding the ${max_wait}s wait budget)"
      exit 1
    fi
    echo "::notice::pull request #$PR head read hit GitHub's rate limit; waiting ${wait_seconds}s until $reset_iso before retrying once"
    sleep "$wait_seconds"
    waited_seconds=$((waited_seconds + wait_seconds))
    rate_limit_retries=$((rate_limit_retries + 1))
    continue
  fi

  if [[ $http_status == 502 || $http_status == 503 || $http_status == 504 ]] && ((transient_retries < 2)); then
    wait_seconds=$((transient_retries == 0 ? 5 : 15))
    if ((waited_seconds + wait_seconds <= max_wait)); then
      transient_retries=$((transient_retries + 1))
      echo "::notice::pull request #$PR head read hit transient HTTP $http_status; waiting ${wait_seconds}s before retry $transient_retries/2"
      sleep "$wait_seconds"
      waited_seconds=$((waited_seconds + wait_seconds))
      continue
    fi
  fi

  cat "$err" >&2
  echo "::error::pull request #$PR did not read"
  exit 1
done

if [[ -z $fields ]]; then
  echo "::error::pull request #$PR did not read"
  exit 1
fi
read -r state repo base head held <<<"$fields"
if [[ $state != open || $repo != "$GITHUB_REPOSITORY" || $base != "$DEFAULT_BRANCH" ]]; then
  echo "::error::pull request #$PR is not an open pull request from this repository into $DEFAULT_BRANCH"
  exit 1
fi
if [[ $head != "$HEAD_SHA" ]]; then
  echo "::error::pull request #$PR's head moved to $head after the dispatch named $HEAD_SHA; no record is posted"
  exit 1
fi
if [[ ${REQUIRE_HOLD:-} == true && $held != true ]]; then
  echo "::error::pull request #$PR is neither a draft nor carries a do-not-merge label; mark it draft or add the eval hold before dispatching a compare run, so no lane merges it while the arms run (docs/review/evals.md)"
  exit 1
fi
echo "pull request #$PR stands at $HEAD_SHA"
