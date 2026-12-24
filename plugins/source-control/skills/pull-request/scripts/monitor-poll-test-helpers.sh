# shellcheck shell=bash
# shellcheck disable=SC2034 # outside-limit: only the suites that source this file read these values
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_repo_root="$SCRIPT_DIR"
while [[ -n "$_repo_root" && ! -f "$_repo_root/.claude-plugin/marketplace.json" ]]; do _repo_root="${_repo_root%/*}"; done
[[ -n "$_repo_root" ]] || {
  echo 'cannot locate repo root (.claude-plugin/marketplace.json)' >&2
  exit 2
}
export FIXTURES="$_repo_root/lib/fixtures/gh-reads-checks"
REF="${SCRIPT_DIR%/*/*/*}/reference/providers/github/pull-request/monitor.md"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
export TMPDIR="$TEST_TMPDIR"

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not installed"

STUB_DIR="$TEST_TMPDIR/stubs"
mkdir -p "$STUB_DIR"

CHECKOUT="$TEST_TMPDIR/checkout" OUTSIDE="$TEST_TMPDIR/outside"
git init -q "$CHECKOUT"
git -C "$CHECKOUT" remote add origin https://github.com/acme/app.git
mkdir -p "$OUTSIDE"
export GIT_CEILING_DIRECTORIES="$TEST_TMPDIR"
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GH_REPO SOURCE_CONTROL_PR_EVENT_TYPES

PLUGIN="$TEST_TMPDIR/plugin"
mkdir -p "$PLUGIN/skills/pull-request/scripts" "$PLUGIN/scripts" "$PLUGIN/lib"
cp -p "$SCRIPT_DIR/monitor-poll.sh" "$SCRIPT_DIR/target-repo.sh" "$SCRIPT_DIR/terminal-pr-subscriptions.sh" "$PLUGIN/skills/pull-request/scripts/"
mkdir -p "$PLUGIN/.claude-plugin"
cp -p "${SCRIPT_DIR%/*/*/*}/lib/github-remote.sh" "${SCRIPT_DIR%/*/*/*}/lib/gh.sh" \
  "${SCRIPT_DIR%/*/*/*}/lib/gh-reads-checks.sh" "${SCRIPT_DIR%/*/*/*}/lib/check-rollup.jq" "$PLUGIN/lib/"
cat >"$PLUGIN/scripts/source-control-review-threads" <<'THREADS_EOF'
#!/usr/bin/env bash
unresolved=0
if [[ -n "${STUB_THREADS_FILE:-}" && -f "$STUB_THREADS_FILE" ]]; then
  unresolved=$(cat "$STUB_THREADS_FILE")
fi
# Counted after the read, so a test that waits on the count may then change the value.
if [[ -n "${STUB_THREADS_COUNT:-}" ]]; then
  tc=$(cat "$STUB_THREADS_COUNT" 2>/dev/null || echo 0)
  echo $((tc + 1)) >"$STUB_THREADS_COUNT"
fi
echo "THREADS_OK unresolved=$unresolved"
THREADS_EOF
chmod +x "$PLUGIN/scripts/source-control-review-threads"
POLL="$PLUGIN/skills/pull-request/scripts/monitor-poll.sh"

EV_FIXTURES="$SCRIPT_DIR/fixtures"
EV_BANNER_FIXTURE="$EV_FIXTURES/gh-event-listen-attach.stderr.txt"
EV_CHECK_SUITE_FIXTURE="$EV_FIXTURES/gh-event-listen-check-suite.jsonl"
EV_LIMIT_FIXTURE="$EV_FIXTURES/gh-event-listen-subscription-limit.stderr.txt"
CODEX_SUMMARY_FIXTURE="$EV_FIXTURES/codex-review-summary-comment.json"
PR_RESPONSE_FIXTURE="$EV_FIXTURES/github-pull-response.json"
export EV_BANNER_FIXTURE EV_LIMIT_FIXTURE PR_RESPONSE_FIXTURE

ev_json() {
  jq -c --arg t "$1" '.type = $t' "$EV_CHECK_SUITE_FIXTURE"
}

cat >"$STUB_DIR/gh" <<'STUB_EOF'
#!/usr/bin/env bash
if [[ "$1 $2" == "event listen" ]]; then
  # One stream per PR: STUB_EV_MODE_<n> overrides STUB_EV_MODE, STUB_EV_FEED_DIR/<n> STUB_EV_FEED.
  ev_pr=$* ev_pr=${ev_pr##*/pull/} ev_pr=${ev_pr%% *}
  [[ -n "${STUB_EV_ARGS:-}" ]] && printf '%s\n' "$*" >>"$STUB_EV_ARGS"
  [[ -n "${STUB_EV_PID:-}" ]] && printf '%s\n' "$$" >>"$STUB_EV_PID"
  ev_mode_var=STUB_EV_MODE_$ev_pr
  ev_feed=${STUB_EV_FEED_DIR:+$STUB_EV_FEED_DIR/$ev_pr}
  case "${!ev_mode_var:-${STUB_EV_MODE:-}}" in
  feed)
    [[ -n "${STUB_EV_LOG:-}" ]] && echo "attached" >>"$STUB_EV_LOG"
    cat "$EV_BANNER_FIXTURE" >&2
    while IFS= read -r ev_line; do
      [[ "$ev_line" == "__EOF__" ]] && exit 0
      printf '%s\n' "$ev_line"
    done <"${ev_feed:-$STUB_EV_FEED}"
    exit 0
    ;;
  silent)
    cat "$EV_BANNER_FIXTURE" >&2
    exec sleep 60
    ;;
  missing)
    echo 'unknown command "event" for "gh"' >&2
    exit 1
    ;;
  403)
    echo "gh: HTTP 403 Forbidden: Event Streams preview access required" >&2
    exit 1
    ;;
  limit)
    cat "$EV_LIMIT_FIXTURE" >&2
    exit 1
    ;;
  limit422)
    echo "HTTP 422: Subscription limit exceeded" >&2
    exit 1
    ;;
  422-other)
    echo "HTTP 422: Validation Failed" >&2
    exit 1
    ;;
  limit-then-silent)
    n_att=$(cat "$STUB_EV_ATTEMPTS" 2>/dev/null || echo 0)
    n_att=$((n_att + 1))
    echo "$n_att" >"$STUB_EV_ATTEMPTS"
    if [[ "$n_att" -eq 1 ]]; then
      echo "HTTP 422: Subscription limit exceeded" >&2
      exit 1
    fi
    cat "$EV_BANNER_FIXTURE" >&2
    exec sleep 60
    ;;
  hang)
    exec sleep 60
    ;;
  *)
    exit 1
    ;;
  esac
fi
if [[ "$1 $2 $3" == "event subscription list" ]]; then
  if [[ -n "${STUB_SUBS_LIST:-}" ]]; then
    printf '%s\n' "$STUB_SUBS_LIST"
    exit 0
  fi
  exit 1
fi
if [[ "$1 $2 $3" == "event subscription delete" ]]; then
  [[ -n "${STUB_SUBS_DELETED:-}" ]] && printf '%s\n' "$4" >>"$STUB_SUBS_DELETED"
  exit 0
fi
if [[ "$1 $2" == "api graphql" && -n "${STUB_SUBS_GQL:-}" ]]; then
  printf '%s\n' "$STUB_SUBS_GQL"
  exit 0
fi
if [[ "$1 $2" == "repo set-default" ]]; then
  echo "No default remote repository has been set." >&2
  exit 0
fi
if [[ "$1 $2" == "api repos/me/app" ]]; then
  echo acme/app
  exit 0
fi
# The PR on acme/app has the cross-repository head me:feature; a bare branch finds nothing.
if [[ "$1 $2" == "pr view" ]]; then
  [[ "$3" == me:feature && " $* " == *" -R acme/app "* ]] && { echo 17; exit 0; }
  echo "no pull requests found for branch \"$3\"" >&2
  exit 1
fi
[[ "$1" == api && " $* " == *" repos/acme/app/"* ]] || exit 1
[[ -n "${STUB_CALLS:-}" ]] && printf '%s\n' "$*" >>"$STUB_CALLS"
# What `gh api -i` prints on a 200: the headers, a blank line, then the body.
reply() { printf 'HTTP/2.0 200 OK\r\n\r\n%s\n' "$1"; }
# The commit's checks: with STUB_CASE, the recorded pages of lib/fixtures/gh-reads-checks/<case> (STUB_EDIT
# serves a page's named edit in its place); without it, three runs a, b and c and the legacy status.
checks_body() {
  local p=1 f n
  if [[ -n "${STUB_CASE:-}" ]]; then
    while [[ -f $FIXTURES/$STUB_CASE/$1-$p.json ]]; do
      f=$FIXTURES/$STUB_CASE/$1-$p.json
      [[ -n ${STUB_EDIT:-} && -f $FIXTURES/$STUB_CASE/$1-$p.edit-$STUB_EDIT.json ]] &&
        f=$FIXTURES/$STUB_CASE/$1-$p.edit-$STUB_EDIT.json
      cat "$f"
      p=$((p + 1))
    done
    return
  fi
  case $1 in
  runs) echo '{"workflow_runs":[]}' ;;
  check-runs)
    if [[ -n "${STUB_B_FILE:-}" && -f "$STUB_B_FILE" ]]; then
      b_status=$(cat "$STUB_B_FILE")
    else
      b_status=${STUB_B:-completed}
    fi
    b_conclusion=null
    [[ "$b_status" == completed ]] && b_conclusion=${STUB_B_CONCLUSION:-'"success"'}
    if [[ -n "${STUB_C_FILE:-}" && -f "$STUB_C_FILE" ]]; then
      c_status=$(cat "$STUB_C_FILE")
    else
      c_status=${STUB_C:-in_progress}
    fi
    c_conclusion=null
    [[ "$c_status" == completed ]] && c_conclusion=${STUB_C_CONCLUSION:-'"success"'}
    echo '{"check_runs":[
    {"name":'"${STUB_A_NAME:-\"a\"}"',"check_suite":{"id":1},"started_at":"2026-01-01T00:00:00Z","status":"completed","conclusion":"success"},
    {"name":"b","check_suite":{"id":1},"started_at":"2026-01-01T00:00:00Z","status":"'"$b_status"'","conclusion":'"$b_conclusion"'},
    {"name":"c","check_suite":{"id":1},"started_at":"2026-01-01T00:00:00Z","status":"'"$c_status"'","conclusion":'"$c_conclusion"'}]}'
    ;;
  status)
    n=$(cat "$GH_STUB_COUNT" 2>/dev/null || echo 0)
    if [[ -n "${STUB_STATUS_AT:-}" && "$n" -ge "$STUB_STATUS_AT" ]]; then
      echo '{"statuses":[{"context":"ci/legacy","state":"success"}]}'
    else
      echo '{"statuses":[]}'
    fi
    ;;
  esac
}
checks_kind=""
case "$*" in
*/actions/runs\?head_sha=*) checks_kind=runs ;;
*/check-runs\?*) checks_kind=check-runs ;;
*/commits/*/status\?*) checks_kind=status ;;
esac
if [[ -n "$checks_kind" ]]; then
  if [[ -n "${STUB_RATE_LIMIT:-}" ]]; then
    # magic-id: allow stub rate-limit reset epoch timestamp in test helper
    echo 'gh-reads: GitHub rate limit cool-down for 600s more (until epoch 1796262804, cooldown-core); not called' >&2
    exit 75
  fi
  [[ "$2" == --paginate && -z "${STUB_FAIL_CHECKS:-}" ]] || exit 1
  checks_body "$checks_kind"
  exit 0
fi
# PR 5 counts its reads in GH_STUB_COUNT and reads STUB_MERGE_FILE; any other PR <n> uses <file>.<n>.
pr_n=$* pr_n=${pr_n##*/pulls/}
case "$*" in
*/pulls/[0-9]*)
  [[ "$pr_n" =~ ^[0-9]+$ ]] || { reply '[]'; exit 0; }
  sfx=""
  [[ "$pr_n" == 5 ]] || sfx=.$pr_n
  n=$(cat "$GH_STUB_COUNT$sfx" 2>/dev/null || echo 0)
  n=$((n + 1))
  echo "$n" >"$GH_STUB_COUNT$sfx"
  [[ -n "${STUB_EV_LOG:-}" ]] && echo "poll:$n" >>"$STUB_EV_LOG"
  merge_at=${STUB_MERGE_AT:-2}
  if [[ -n "${STUB_MERGE_FILE:-}" && -f "$STUB_MERGE_FILE$sfx" ]]; then
    merge_at=$(cat "$STUB_MERGE_FILE$sfx")
  fi
  [[ "$n" -lt "$merge_at" ]] && merged=false || merged=true
  head_sha=1111111111111111111111111111111111111111
  if [[ -n "${STUB_HEAD_SHA_FILE:-}" && -f "$STUB_HEAD_SHA_FILE" ]]; then
    head_sha=$(cat "$STUB_HEAD_SHA_FILE")
  fi
  [[ -n "${STUB_CASE:-}" ]] && head_sha=$(jq -r .sha "$FIXTURES/$STUB_CASE/status-1.json")
  ms=""
  if [[ -n "${STUB_MERGEABLE_STATE_FILE:-}" && -f "$STUB_MERGEABLE_STATE_FILE" ]]; then
    ms=$(cat "$STUB_MERGEABLE_STATE_FILE")
  elif [[ -n "${STUB_MERGEABLE_STATE:-}" ]]; then
    ms=$STUB_MERGEABLE_STATE
  fi
  if [[ -n "$ms" ]]; then
    reply "$(jq -c --argjson merged "$merged" --arg sha "$head_sha" --arg ms "$ms" \
      '.state = "open" | .merged = $merged | .head.sha = $sha | .mergeable_state = $ms' "$PR_RESPONSE_FIXTURE")"
  else
    reply '{"state":"open","merged":'"$merged"',"head":{"sha":"'"$head_sha"'"}}'
  fi
  ;;
*/issues/[0-9]*/comments*)
  if [[ -n "${STUB_ISSUE_COMMENTS_FILE:-}" && -f "$STUB_ISSUE_COMMENTS_FILE" ]]; then
    reply "$(cat "$STUB_ISSUE_COMMENTS_FILE")"
  else
    reply '[]'
  fi
  ;;
*) reply '[]' ;;
esac
exit 0
STUB_EOF
chmod +x "$STUB_DIR/gh"

run_poll() {
  rm -f "$TEST_TMPDIR/count"
  (cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" GH_STUB_COUNT="$TEST_TMPDIR/count" \
    timeout 30 bash "$POLL" --pr 5 --interval 0 --checkout "${TEST_CHECKOUT:-$CHECKOUT}" "$@" 2>&1)
}

start_poll() {
  local dir="$1"
  shift
  (cd "$OUTSIDE" && PATH="$STUB_DIR:$PATH" GH_STUB_COUNT="$dir/count" \
    timeout "${POLL_TIMEOUT:-15}" bash "$POLL" "$@" --checkout "$CHECKOUT" >"$dir/out" 2>&1) &
  mp_pid=$!
}

finish_poll() {
  wait "$mp_pid"
  rc=$?
  out=$(cat "$1/out")
}

poll_alive() {
  kill -0 "$mp_pid" 2>/dev/null && echo yes || echo no
}

wait_count() {
  local file="$1" target="$2"
  for _ in $(seq 100); do
    [[ "$(cat "$file" 2>/dev/null || echo 0)" -ge "$target" ]] && return 0
    sleep 0.05
  done
  return 1
}

all_gone() {
  local p
  while IFS= read -r p; do
    kill -0 "$p" 2>/dev/null && echo "running $p" && return
  done <"$1"
  echo gone
}
