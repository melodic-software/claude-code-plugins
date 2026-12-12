#!/usr/bin/env bash
# shellcheck disable=SC2310 # helper functions intentionally return non-zero inside conditionals
set -euo pipefail
umask 077

BROKER_URL="${BROKER_URL:-}"
AUDIENCE="${AUDIENCE:-}"
LANE="${LANE:-}"
ACTIVITY="${ACTIVITY:-}"
PR_NUMBER="${PR_NUMBER:-}"
RELEASE="${RELEASE:-}"
EFFECT="${EFFECT:-}"
CONTENTS="${CONTENTS:-}"
PULL_REQUESTS="${PULL_REQUESTS:-}"
ISSUES="${ISSUES:-}"
ACTIONS="${ACTIONS:-}"
ACTIONS_VARIABLES="${ACTIONS_VARIABLES:-}"
HEAD_SHA="${HEAD_SHA:-}"
DEFAULT_BRANCH="${DEFAULT_BRANCH:-}"
API_TOKEN="${API_TOKEN:-}"
RUNNER_TEMP="${RUNNER_TEMP:-}"
GITHUB_API_URL="${GITHUB_API_URL:-}"
GITHUB_REPOSITORY="${GITHUB_REPOSITORY:-}"
GITHUB_REPOSITORY_ID="${GITHUB_REPOSITORY_ID:-}"
GITHUB_STEP_SUMMARY="${GITHUB_STEP_SUMMARY:-}"
GITHUB_OUTPUT="${GITHUB_OUTPUT:-}"

fail() {
  echo "::error${2:+ title=$2}::$1"
  printf -- '- %s\n' "$1" >>"$GITHUB_STEP_SUMMARY"
  printf 'failure-reason=%s\n' "$1" >>"$GITHUB_OUTPUT"
  exit 1
}
one_line() { tr -cd '[:print:]' | cut -c1-300; }

[[ -n "$BROKER_URL" ]] || fail "lane-token-unconfigured: the LANES_BROKER_URL variable is empty"
[[ -n "$AUDIENCE" ]] || fail "lane-token-unconfigured: the LANES_BROKER_AUDIENCE variable is empty"
[[ $BROKER_URL =~ ^https://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._/-]*)?$ ]] ||
  fail "lane-token-unconfigured: LANES_BROKER_URL is not an https URL"
[[ $AUDIENCE =~ ^[A-Za-z0-9._:-]+$ ]] ||
  fail "lane-token-unconfigured: LANES_BROKER_AUDIENCE holds characters an audience cannot"
name='^[a-z][a-z0-9]*(-[a-z0-9]+)*$'
[[ $LANE =~ $name && $ACTIVITY =~ $name ]] || fail "the lane and activity must be kebab-case names"
SUPERSEDED_OK=${SUPERSEDED_OK:-false}
[[ $SUPERSEDED_OK == true || $SUPERSEDED_OK == false ]] || fail "superseded-ok must be true or false"
KILL_SWITCH_OK=${KILL_SWITCH_OK:-false}
[[ $KILL_SWITCH_OK == true || $KILL_SWITCH_OK == false ]] || fail "kill-switch-ok must be true or false"
RATE_LIMIT_HOLD_OK=${RATE_LIMIT_HOLD_OK:-false}
[[ $RATE_LIMIT_HOLD_OK == true || $RATE_LIMIT_HOLD_OK == false ]] || fail "rate-limit-hold-ok must be true or false"
PR_NOT_OPEN_OK=${PR_NOT_OPEN_OK:-false}
[[ $PR_NOT_OPEN_OK == true || $PR_NOT_OPEN_OK == false ]] || fail "pr-not-open-ok must be true or false"
PR_WORKFLOW_CHANGE_OK=${PR_WORKFLOW_CHANGE_OK:-false}
[[ $PR_WORKFLOW_CHANGE_OK == true || $PR_WORKFLOW_CHANGE_OK == false ]] ||
  fail "pr-workflow-change-ok must be true or false"
if [[ "$PR_WORKFLOW_CHANGE_OK" == true ]]; then
  [[ -n $PR_NUMBER && $HEAD_SHA =~ ^[0-9a-f]{40}$ &&
    $DEFAULT_BRANCH =~ ^[A-Za-z0-9._-]+$ && -n $API_TOKEN ]] ||
    fail "pr-workflow-change-ok needs a PR number, a head SHA, the default branch and a GitHub token"
fi
[[ $EFFECT =~ $name ]] || fail "the effect must be a kebab-case name"
for value in "$CONTENTS" "$PULL_REQUESTS" "$ISSUES"; do
  [[ $value == read || $value == write ]] ||
    fail "the resolved grant must be read or write for contents, pull-requests and issues"
done
[[ -z $ACTIONS || $ACTIONS == read ]] || fail "the resolved grant's actions must be read or empty"
[[ -z $ACTIONS_VARIABLES || $ACTIONS_VARIABLES == write ]] || fail "the resolved grant's actions-variables must be write or empty"
[[ -z $PR_NUMBER || $PR_NUMBER =~ ^[1-9][0-9]{0,9}$ ]] || fail "the PR number is malformed"
[[ -z $RELEASE || $RELEASE =~ ^(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,5})$ ]] ||
  fail "the release must be one MAJOR.MINOR.PATCH"
[[ -z $RELEASE || -z $PR_NUMBER ]] || fail "a release goes without a PR number"
[[ -n ${ACTIONS_ID_TOKEN_REQUEST_URL:-} && -n ${ACTIONS_ID_TOKEN_REQUEST_TOKEN:-} ]] ||
  fail "the job cannot request an OIDC token; it needs permissions id-token: write"

response="$RUNNER_TEMP/lane-token-response.json"
headers="$RUNNER_TEMP/lane-token-headers.txt"
oidc_headers="$RUNNER_TEMP/lane-token-oidc-headers.txt"
compare="$RUNNER_TEMP/lane-token-compare.json"
issued=""
revoke() {
  printf 'Authorization: Bearer %s\n' "$1" |
    curl -sS -o /dev/null -w '%{http_code}' --max-time 30 -X DELETE -H @- \
      -H 'Accept: application/vnd.github+json' -H 'X-GitHub-Api-Version: 2022-11-28' \
      "$GITHUB_API_URL/installation/token" || true
}
cleanup() {
  local rc=$?
  rm -f "$response" "$headers" "$oidc_headers" "$compare"
  if [[ "$rc" -ne 0 ]] && [[ -n "$issued" ]]; then
    echo "Revoke attempt returned $(revoke "$issued")"
  fi
}
trap cleanup EXIT

body=$(jq -cn --arg lane "$LANE" --arg activity "$ACTIVITY" --arg pr "$PR_NUMBER" --arg release "$RELEASE" \
  '{lane: $lane, activity: $activity}
    + (if $pr == "" then {} else {pr_number: ($pr | tonumber)} end)
    + (if $release == "" then {} else {release: $release} end)')

field_of() { jq -r --arg key "$1" 'if type == "object" and (.[$key] | type) == "string" then .[$key] else "" end' "$response"; }
reason_of() { field_of reason 2>/dev/null || true; }
detail_of() { field_of detail 2>/dev/null | one_line || true; }
skip() {
  printf -- '- %s\n' "$1" >>"$GITHUB_STEP_SUMMARY"
  [[ -z "${2:-}" ]] || echo "skip-reason=$2" >>"$GITHUB_OUTPUT"
  exit 0
}

backoff=(20 40)
budget=60
attempt=0
waited=0
retried=""
rate_limit=""
retry_after() {
  [[ -f "$1" ]] || return 0
  tr -d '\r' <"$1" |
    awk -F': *' 'tolower($1) == "retry-after" && $2 ~ /^[0-9]+$/ && length($2) <= 6 { v = $2 + 0 } END { print v }'
}
backoff_delay() {
  delay=$((RANDOM % (backoff[attempt] + 1)))
  [[ -z $1 || $1 -le $delay ]] || delay=$1
  [[ $((waited + delay)) -le "$budget" ]]
}
while :; do
  rm -f "$oidc_headers"
  rc=0
  raw=$(printf 'Authorization: bearer %s\n' "$ACTIONS_ID_TOKEN_REQUEST_TOKEN" |
    curl -sS --fail --max-time 30 -D "$oidc_headers" -H @- "$ACTIONS_ID_TOKEN_REQUEST_URL&audience=$AUDIENCE") || rc=$?
  if [[ "$rc" -ne 0 ]]; then
    code=""
    [[ ! -f "$oidc_headers" ]] ||
      code=$(tr -d '\r' <"$oidc_headers" | awk '$1 ~ /^HTTP\// { c = $2 } END { print c }') || code=""
    title="GitHub server error"
    case $rc in
      22)
        [[ $code =~ ^(5[0-9][0-9]|429)$ ]] || fail "the OIDC token request failed"
        [[ "$code" != 429 ]] || title="GitHub rate limit"
        why="HTTP $code"
        ;;
      6 | 7 | 16 | 18 | 28 | 35 | 52 | 55 | 56) why="curl exit $rc" ;;
      *) fail "the OIDC token request failed" ;;
    esac
    final="the OIDC token request failed: $why on attempt $((attempt + 1)) of $((${#backoff[@]} + 1))"
    [[ "$attempt" -lt ${#backoff[@]} ]] || fail "$final" "$title"
    after=$(retry_after "$oidc_headers") || after=""
    backoff_delay "$after" || fail "$final; the next wait would pass the 1-minute retry budget" "$title"
    retried="a failed OIDC token request ($why)"
    attempt=$((attempt + 1))
    waited=$((waited + delay))
    echo "::warning::lane-token-retry: the OIDC token request failed: $why; retry $attempt of ${#backoff[@]} in ${delay}s"
    sleep "$delay"
    continue
  fi
  oidc=$(jq -r 'if type == "object" and (.value | type) == "string" then .value else "" end' <<<"$raw") ||
    fail "the OIDC token request failed"
  unset raw
  [[ -n "$oidc" ]] || fail "the OIDC token request returned no token"
  echo "::add-mask::$oidc"
  status=$(printf 'Authorization: Bearer %s\n' "$oidc" |
    curl -sS --proto '=https' --max-time 60 -o "$response" -D "$headers" -w '%{http_code}' -X POST -H @- \
      -H 'Content-Type: application/json' --data-binary "$body" "$BROKER_URL") || status=000
  unset oidc
  reason=$(reason_of)
  [[ $status == 503 && $attempt -lt ${#backoff[@]} && $reason =~ ^github-(unavailable|rate-limited)$ ]] || break
  after=$(retry_after "$headers") || after=""
  if [[ "$reason" == github-rate-limited ]]; then
    delay=${after:-60}
    if [[ $((waited + delay)) -gt "$budget" ]]; then
      limit=$(jq -r 'if (.limit | type) == "string" then .limit else "" end' "$response" 2>/dev/null) || limit=""
      [[ $limit =~ ^(primary|secondary)$ ]] || limit=unknown
      resource=$(jq -r 'if (.resource | type) == "string" then .resource else "" end' "$response" 2>/dev/null) || resource=""
      [[ $resource =~ ^[a-z_]{1,40}$ ]] || resource=""
      resets=$(jq -rn --argjson s "$delay" 'now + $s | ceil | todate')
      when="resets at"
      [[ -n "$after" ]] || when="sent no Retry-After, so its earliest retry is"
      rate_limit="; GitHub's $limit rate limit${resource:+ ($resource)} $when $resets, past the 1-minute retry budget"
      break
    fi
    jitter=$((RANDOM % 21))
    [[ "$jitter" -le $((budget - waited - delay)) ]] || jitter=$((budget - waited - delay))
    delay=$((delay + jitter))
  else
    backoff_delay "$after" || break
  fi
  detail=$(detail_of)
  retried="503 with reason $reason${detail:+: $detail}"
  attempt=$((attempt + 1))
  waited=$((waited + delay))
  echo "::warning::lane-token-retry: the broker answered $retried; retry $attempt of ${#backoff[@]} in ${delay}s"
  sleep "$delay"
done

if [[ "$status" == 000 ]]; then
  fail "broker-unreachable: the lanes token broker gave no response${retried:+, after $retried}"
fi
if [[ "$status" != 200 ]]; then
  reason=$(reason_of)
  [[ $reason =~ ^[a-z]+(-[a-z]+)*$ ]] || reason=unknown
  detail=$(detail_of)
  [[ $retried != "503 with reason $reason" && $retried != "503 with reason $reason: "* ]] || retried=""
  [[ "$reason" != mint-unavailable ]] ||
    detail="$detail; final: the broker had reserved this job's one mint, so no retry can mint it"
  detail="$detail$rate_limit${retried:+, after $retried}"
  if [[ $SUPERSEDED_OK == true && $status == 403 && $reason == workflow-modified ]]; then
    msg="lane-token-superseded: $LANE.yml changed on the default branch after this run started, so a newer run of it does this work; this run takes no token and skips the rest"
    echo "::warning::$msg"
    skip "$msg"
  fi
  if [[ $KILL_SWITCH_OK == true && $status == 403 && $reason == kill-switch ]]; then
    msg="lane-token-stopped: the broker refused the token because a lanes kill switch is on, a designed stop; this run takes no token and skips the rest"
    echo "::notice::$msg"
    skip "$msg" kill-switch
  fi
  if [[ $RATE_LIMIT_HOLD_OK == true && $status == 503 && $reason == github-rate-limited ]]; then
    msg="lane-token-held: the broker answered 503 github-rate-limited after its retries${rate_limit}; this run takes no token and skips the rest, and the next run asks again"
    echo "::notice title=Lane token hold::$msg"
    skip "$msg" rate-limited
  fi
  if [[ $PR_NOT_OPEN_OK == true && $status == 403 && $reason == pr-not-eligible && -n $PR_NUMBER &&
    $(detail_of) == "pull request $PR_NUMBER is not open" ]]; then
    msg="lane-token-pr-closed: the broker refused the token because pull request $PR_NUMBER is not open, so it merged or closed while this run waited; this run takes no token and skips the rest"
    echo "::notice::$msg"
    skip "$msg" pr-not-open
  fi
  if [[ $PR_WORKFLOW_CHANGE_OK == true && $status == 403 && $reason == workflow-modified ]]; then
    raw=$(field_of detail 2>/dev/null) || raw=""
    file=""
    why=""
    if [[ $raw =~ ^(\.github/workflows/[A-Za-z0-9._-]+\.ya?ml)\ differs\ from\ refs/heads/([A-Za-z0-9._-]+)$ &&
      ${BASH_REMATCH[2]} == "$DEFAULT_BRANCH" ]]; then
      file=${BASH_REMATCH[1]}
    else
      why="the refusal names no workflow file against refs/heads/$DEFAULT_BRANCH"
    fi
    if [[ -n "$file" ]]; then
      if printf 'Authorization: Bearer %s\n' "$API_TOKEN" |
        curl -sS --fail --proto '=https' --max-time 30 -o "$compare" -H @- \
          -H 'Accept: application/vnd.github+json' -H 'X-GitHub-Api-Version: 2022-11-28' \
          "$GITHUB_API_URL/repos/$GITHUB_REPOSITORY/compare/$DEFAULT_BRANCH...$HEAD_SHA"; then
        touched=$(jq --arg f "$file" \
          'type == "object" and (.files | type) == "array" and any(.files[]; .filename == $f or .previous_filename == $f)' \
          "$compare" 2>/dev/null) || touched=false
        [[ "$touched" == true ]] || why="the pull request's diff at $HEAD_SHA does not change $file"
      else
        why="the compare of $DEFAULT_BRANCH...$HEAD_SHA could not be read"
      fi
    fi
    if [[ -z "$why" ]]; then
      msg="lane-token-skipped: the broker refused the token as workflow-modified because this pull request changes $file; no lane run gets a token while it does, so the activity is skipped"
      echo "::notice::$msg"
      skip "$msg" workflow-modified
    fi
    detail="$detail; not skipped: $why"
  fi
  fail "lane-token-denied: the broker answered $status with reason $reason${detail:+: $detail}"
fi

token=$(field_of token) || token=""
[[ $token =~ ^[A-Za-z0-9_.-]+$ ]] || fail "lane-token-denied: the broker's 200 carries no usable token"
echo "::add-mask::$token"
issued=$token

got=$(jq -c '{effect, permissions, lane, activity, repository_ids}' "$response")
want=$(jq -cn --arg effect "$EFFECT" --arg c "$CONTENTS" --arg p "$PULL_REQUESTS" --arg i "$ISSUES" \
  --arg a "$ACTIONS" --arg v "$ACTIONS_VARIABLES" --arg lane "$LANE" --arg activity "$ACTIVITY" --arg repo "$GITHUB_REPOSITORY_ID" \
  '{effect: $effect, permissions: ({contents: $c, pull_requests: $p, issues: $i} + (if $a == "" then {} else {actions: $a} end)
    + (if $v == "" then {} else {actions_variables: $v} end)),
    lane: $lane, activity: $activity, repository_ids: [($repo | tonumber)]}')
if [[ "$(jq -n --argjson got "$got" --argjson want "$want" '$got == $want')" != true ]]; then
  fail "effect-mismatch: the broker granted $(one_line <<<"$got"), this job resolved $want"
fi

expires=$(jq -r '.expires_at // ""' "$response" | one_line)
mint_id=$(jq -r '.mint_id // ""' "$response" | one_line)
[[ $mint_id =~ ^[0-9]+-[0-9]+$ ]] || fail "lane-token-denied: the broker's 200 carries no mint id"
{
  echo "token=$token"
  echo "expires-at=$expires"
  echo "mint-id=$mint_id"
} >>"$GITHUB_OUTPUT"
# shellcheck disable=SC2016 # backticks are Markdown, not command substitution
printf -- '- Lane token minted: effect `%s`, mint `%s`, expires `%s`\n' "$EFFECT" "$mint_id" "$expires" >>"$GITHUB_STEP_SUMMARY"
issued=""
quota=$(jq -r 'if type == "object" and has("rate_limit") then .rate_limit
  | if type == "object" and ([.remaining, .limit, .reset] | all(type == "number" and . >= 0 and . == floor))
    then "\(.remaining) \(.limit) \(.reset)" else "malformed" end
  else "" end' "$response" 2>/dev/null) || quota=malformed
if [[ $quota =~ ^([0-9]{1,9})\ ([0-9]{1,9})\ ([0-9]{1,12})$ ]] &&
  [[ "${BASH_REMATCH[1]}" -le "${BASH_REMATCH[2]}" ]] && [[ "${BASH_REMATCH[2]}" -gt 0 ]]; then
  remaining=${BASH_REMATCH[1]}
  limit=${BASH_REMATCH[2]}
  resets=$(jq -rn --argjson s "${BASH_REMATCH[3]}" '$s | todate') || resets=unknown
  echo "::notice title=api-budget::mint lanes-app core remaining=$remaining used=$((limit - remaining)) limit=$limit reset=$resets"
  # shellcheck disable=SC2016 # backticks are Markdown, not command substitution
  printf -- '- Lanes App REST quota at mint: `%s` of `%s` remaining, resets `%s`\n' "$remaining" "$limit" "$resets" >>"$GITHUB_STEP_SUMMARY"
elif [[ -n "$quota" ]]; then
  echo "::warning::lane-token-quota-unread: the broker's rate_limit is not remaining, limit and reset as whole numbers, remaining at most limit"
fi
