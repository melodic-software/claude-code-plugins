#!/usr/bin/env bash
# portability-scope: the GitHub implementation of the pull-request skill's waits; every read is a gh call.
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/source-control/lib/gh.sh
source "${SCRIPT_DIR%/*/*/*}/lib/gh.sh"

usage() {
  cat <<'EOF'
ready-wait.sh: the pull-request skill's waits on one pull request: its head and CI runs around
the ready flip, and the merge queue.

Usage:
  ready-wait.sh head-left --pr <n> --sha <sha>       up to 60 s
  ready-wait.sh head      --pr <n> --sha <sha>       up to 60 s
  ready-wait.sh push-runs --sha <sha>                up to 90 s, a read every 10 s
  ready-wait.sh ready-run --sha <sha> --before <ids> up to 120 s, a read every 10 s
  ready-wait.sh queue     --pr <n>                   until the pull request leaves the merge queue

  head-left  waits until the pull request's head is read and differs from --sha
  head       waits until the pull request's head equals --sha
  push-runs  waits until the count of pull_request runs for --sha is above zero and unchanged
             across two reads
  ready-run  waits until a pull_request run for --sha has an id not in --before, a JSON array
             of run ids
  queue      waits until the pull request reads MERGED (prints merged), or anything other than
             open and in the merge queue

head, head-left and queue wait on the pull request's events (gh event listen with the event set
lib/gh.sh names) and read the pull request when the stream attaches and after each event. A
head wait reads once more when its stream times out. queue re-attaches every 600 s, and the read
after each attach is the safety read that sees the pull request leave the queue, which sends no
event. Where no stream attaches (gh older than 2.105.0, or an account without GitHub Event
Streams), they read every 10 s instead (queue: every 90 s); when gh rejected the stream with the
error it gives when the account's event subscription limit may have been reached, it prunes
terminal-PR subscriptions through terminal-pr-subscriptions.sh and retries once before printing an
EVENTS-LIMIT line on stderr and falling back to timer reads. No event marks a workflow run's
registration, so push-runs and ready-run read the run list, over REST like the head reads, where
an unchanged answer is a 304 that costs no rate limit.

The reads name no repository: GH_REPO or the current directory's remote picks it, as in the
skill's other blocks.

Exit codes:
  0  the awaited state was seen
  1  timed out, the pull request left the merge queue unmerged, a queue read failed, or an
     invalid argument
EOF
  exit 0
}

die() {
  printf 'ready-wait: %s\n' "$1" >&2
  exit 1
}

(($# > 0)) || die "a subcommand is required (use --help)"
case "$1" in
  -h | --help) usage ;;
  head-left | head | push-runs | ready-run | queue) CMD="$1" ;;
  *) die "unknown subcommand $(printf '%q' "$1") (use --help)" ;;
esac
shift

PR="" SHA="" BEFORE=""
while (($# > 0)); do
  case "$1" in
    --pr | --sha | --before)
      (($# >= 2)) || die "$1 needs a value"
      case "$1" in
        --pr) PR="$2" ;;
        --sha) SHA="$2" ;;
        *) BEFORE="$2" ;;
      esac
      shift 2
      ;;
    *) die "unknown argument $(printf '%q' "$1") (use --help)" ;;
  esac
done
if [[ "$CMD" == queue ]]; then
  [[ -z "$SHA" ]] || die "--sha does not go with queue"
else
  [[ "$SHA" =~ ^[0-9a-f]{40}$ ]] || die "--sha must be a full 40-character commit sha"
fi
if [[ "$CMD" == head || "$CMD" == head-left || "$CMD" == queue ]]; then
  [[ "$PR" =~ ^[1-9][0-9]*$ ]] || die "$CMD needs --pr <number>"
else
  [[ -z "$PR" ]] || die "--pr goes with head, head-left and queue"
fi
if [[ "$CMD" == ready-run ]]; then
  [[ "$BEFORE" =~ ^\[[0-9,[:space:]]*\]$ ]] || die "ready-run needs --before <JSON array of run ids>"
else
  [[ -z "$BEFORE" ]] || die "--before goes with ready-run"
fi
ATTACH_TIMEOUT=${READY_WAIT_ATTACH_TIMEOUT:-10}
[[ "$ATTACH_TIMEOUT" =~ ^[1-9][0-9]*$ ]] || ATTACH_TIMEOUT=10

URL="" LISTENER=""
stop_listener() {
  [[ -z "$LISTENER" ]] || kill "$LISTENER" 2>/dev/null
  LISTENER=""
  return 0
}
trap stop_listener EXIT

prune_terminal_subscriptions() {
  local prune_script="$SCRIPT_DIR/terminal-pr-subscriptions.sh" id pruned=0
  [[ -f "$prune_script" ]] || return 1
  while IFS= read -r id; do
    [[ -n "$id" ]] || continue
    gh event subscription delete "$id" >/dev/null 2>&1 && pruned=$((pruned + 1))
  done < <(bash "$prune_script" 2>/dev/null)
  ((pruned > 0))
}

wait_events() {
  local end=$((SECONDS + $1)) attempt=0 rem line rc limit hit_limit
  while ((attempt < 2)); do
    rem=$((end - SECONDS))
    ((rem > 0)) || return 1
    attempt=$((attempt + 1))
    rc=1
    limit=$ATTACH_TIMEOUT
    hit_limit=0
    exec 3< <(
      (
        printf '__PID__ %s\n' "${BASHPID:-$(sh -c 'echo "$PPID"')}"
        exec gh event listen --follow --resource "$URL" --event "$GH_PR_EVENT_TYPES" --timeout "${rem}s" 2>&1
      )
      printf '__EXIT__ %s\n' "$?"
    )
    while IFS= read -r -t "$limit" line <&3; do
      case "$line" in
        "__PID__ "*) LISTENER=${line#__PID__ } ;;
        "__EXIT__ 8") rc=8 && break ;;
        "__EXIT__ "*) break ;;
        *"Listening for events."* | "{"*)
          limit=$((rem + 10))
          "$2" && rc=0 && break
          ;;
        # https://github.com/cli/cli/blob/v2.107.0/pkg/cmd/event/client/client.go#L34 (ErrSubscriptionLimit since gh 2.105.0)
        *"subscription limit may have been reached"* | *"Subscription limit exceeded"* | *"HTTP 422"*[Ss][Uu][Bb][Ss][Cc][Rr][Ii][Pp][Tt][Ii][Oo][Nn]* | *[Ss][Uu][Bb][Ss][Cc][Rr][Ii][Pp][Tt][Ii][Oo][Nn]*"HTTP 422"*)
          hit_limit=1
          ;;
        *) ;;
      esac
    done
    stop_listener
    exec 3<&-
    if ((rc == 0 || rc == 8)); then
      return "$rc"
    fi
    if ((hit_limit == 1)); then
      if ((attempt == 1)) && prune_terminal_subscriptions && ((end - SECONDS > 0)); then
        continue
      fi
      printf "ready-wait: EVENTS-LIMIT — gh rejected the event stream, possibly for the account's subscription limit; reading on a timer instead\n" >&2
    fi
    return "$rc"
  done
  return 1
}

poll_head() {
  local n=$((($1 + 9) / 10))
  for _ in $(seq "$n"); do
    sleep 10
    head_seen && return 0
  done
  return 1
}

head_seen() {
  local out now
  out=$(gh api "repos/{owner}/{repo}/pulls/$PR" --jq '"\(.head.sha) \(.html_url)"') || out=""
  now=${out%% *}
  [[ "$out" =~ \ (https://[^[:space:]]+/pull/[0-9]+)$ ]] && URL=${BASH_REMATCH[1]}
  if [[ "$CMD" == head ]]; then
    [[ "$now" == "$SHA" ]]
  else
    [[ -n "$now" && "$now" != "$SHA" ]]
  fi
}

queue_left() {
  local out state
  out=$(gh api graphql -F owner='{owner}' -F name='{repo}' -F number="$PR" -f query='
    query($owner: String!, $name: String!, $number: Int!) {
      repository(owner: $owner, name: $name) { pullRequest(number: $number) { state isInMergeQueue url } } }' \
    --jq '.data.repository.pullRequest | "\(.state) \(.isInMergeQueue) \(.url)"') ||
    die "the queue read failed: hold and report it"
  [[ "$out" =~ \ (https://[^[:space:]]+/pull/[0-9]+)$ ]] && URL=${BASH_REMATCH[1]}
  state=${out% *}
  case "$state" in
    MERGED*)
      echo merged
      exit 0
      ;;
    "OPEN true") return 1 ;;
    *) die "PR left the merge queue unmerged ($state)" ;;
  esac
}

run_count() {
  local n
  n=$(gh api "repos/{owner}/{repo}/actions/runs?head_sha=$SHA&event=pull_request&per_page=100" \
    --jq "[.workflow_runs[].id] | $1") || n=0
  [[ "$n" =~ ^[0-9]+$ ]] || n=0
  printf '%s\n' "$n"
}

case "$CMD" in
  head-left | head)
    DEADLINE=$((SECONDS + 60))
    head_seen && exit 0
    rc=1
    if [[ -n "$URL" ]]; then
      wait_events $((DEADLINE - SECONDS)) head_seen
      rc=$?
    fi
    case $rc in
      0) exit 0 ;;
      8) head_seen && exit 0 ;;
      *) poll_head $((DEADLINE - SECONDS)) && exit 0 ;;
    esac
    ;;
  queue)
    queue_left
    while [[ -n "$URL" ]]; do
      wait_events 600 queue_left
      (($? == 8)) || break
    done
    while :; do
      sleep 90
      queue_left
    done
    ;;
  push-runs)
    PREV=0
    for _ in $(seq 9); do
      N=$(run_count 'length')
      ((N > 0 && N == PREV)) && exit 0
      PREV=$N
      sleep 10
    done
    ;;
  ready-run)
    for _ in $(seq 12); do
      N=$(run_count "map(select(. as \$id | $BEFORE | index(\$id) | not)) | length")
      ((N > 0)) && exit 0
      sleep 10
    done
    ;;
  *) die "unknown subcommand $CMD" ;;
esac
exit 1
