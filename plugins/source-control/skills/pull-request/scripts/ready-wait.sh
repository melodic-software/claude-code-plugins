#!/usr/bin/env bash
# portability-scope: the GitHub implementation of the ready flip's bounded waits; every read is a gh call.
set -uo pipefail
# shellcheck source=../../../lib/gh.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../../lib/gh.sh"

usage() {
  cat <<'EOF'
ready-wait.sh: the ready flip's bounded waits, one gh read every 5 seconds.

Usage:
  ready-wait.sh head-left --pr <n> --sha <sha>       12 polls, 60 s
  ready-wait.sh head      --pr <n> --sha <sha>       12 polls, 60 s
  ready-wait.sh push-runs --sha <sha>                18 polls, 90 s
  ready-wait.sh ready-run --sha <sha> --before <ids> 24 polls, 120 s

  head-left  waits until the pull request's headRefOid is read and differs from --sha
  head       waits until the pull request's headRefOid equals --sha
  push-runs  waits until the count of pull_request runs for --sha is above zero and unchanged
             across two polls
  ready-run  waits until a pull_request run for --sha has an id not in --before, a JSON array
             of run ids

The gh reads name no repository: GH_REPO or the current directory's remote picks it, as in the
skill's other blocks.

Exit codes:
  0  the awaited state was seen
  1  timed out, or an invalid argument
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
  head-left | head | push-runs | ready-run) CMD="$1" ;;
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
[[ "$SHA" =~ ^[0-9a-f]{40}$ ]] || die "--sha must be a full 40-character commit sha"
if [[ "$CMD" == head || "$CMD" == head-left ]]; then
  [[ "$PR" =~ ^[1-9][0-9]*$ ]] || die "$CMD needs --pr <number>"
else
  [[ -z "$PR" ]] || die "--pr goes with head and head-left"
fi
if [[ "$CMD" == ready-run ]]; then
  [[ "$BEFORE" =~ ^\[[0-9,[:space:]]*\]$ ]] || die "ready-run needs --before <JSON array of run ids>"
else
  [[ -z "$BEFORE" ]] || die "--before goes with ready-run"
fi

run_count() {
  local n
  n=$(gh run list --commit "$SHA" --event pull_request -L 100 --json databaseId -q "$1") || n=0
  [[ "$n" =~ ^[0-9]+$ ]] || n=0
  printf '%s\n' "$n"
}

pr_head() {
  gh pr view "$PR" --json headRefOid -q '.headRefOid'
}

case "$CMD" in
  head-left)
    for _ in $(seq 12); do
      NOW=$(pr_head) || NOW=""
      [[ -n "$NOW" && "$NOW" != "$SHA" ]] && exit 0
      sleep 5
    done
    ;;
  head)
    for _ in $(seq 12); do
      [[ "$(pr_head)" == "$SHA" ]] && exit 0
      sleep 5
    done
    ;;
  push-runs)
    PREV=0
    for _ in $(seq 18); do
      N=$(run_count 'length')
      ((N > 0 && N == PREV)) && exit 0
      PREV=$N
      sleep 5
    done
    ;;
  ready-run)
    for _ in $(seq 24); do
      N=$(run_count "map(select(.databaseId as \$id | $BEFORE | index(\$id) | not)) | length")
      ((N > 0)) && exit 0
      sleep 5
    done
    ;;
  *) die "unknown subcommand $CMD" ;;
esac
exit 1
