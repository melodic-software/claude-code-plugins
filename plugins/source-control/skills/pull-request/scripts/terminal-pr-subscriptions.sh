#!/usr/bin/env bash
# portability-scope: the GitHub implementation of the event-subscription prune; every read is a gh call.
set -uo pipefail
# shellcheck source=../../../lib/gh.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../../lib/gh.sh"

usage() {
  cat <<'EOF'
terminal-pr-subscriptions.sh: print the ID of each gh event subscription on this account whose
resource is a pull request that reads MERGED or CLOSED, one per line. It deletes nothing.

Usage:
  terminal-pr-subscriptions.sh

One gh event subscription list read, then one GraphQL read of the state of each distinct pull
request (100 per read). Never printed: a subscription on an open pull request, on a resource that
is not a github.com pull request, or on a pull request whose state did not read, and an ID that
starts with - or has any character other than a letter, digit, _ or -. When a state read answers
with errors beside its data (a pull request this account cannot read), the states that read are
still judged and stderr says some did not.

Exit codes:
  0  read: the IDs printed, or none
  1  a read failed: nothing printed
  2  invalid argument
  5  prerequisite missing (gh, jq)
EOF
  exit 0
}

die() {
  printf 'terminal-pr-subscriptions: %s\n' "$2" >&2
  exit "$1"
}

if (($# > 0)); then
  case "$1" in
    -h | --help) usage ;;
    *) die 2 "unknown argument $(printf '%q' "$1") (use --help)" ;;
  esac
fi
gh_require 5
command -v jq >/dev/null 2>&1 || die 5 "jq not found on PATH"

PR_URL='^https://github\.com/[A-Za-z0-9-]+/[A-Za-z0-9._-]+/pull/[1-9][0-9]*$'
BATCH=100

subs=$(gh event subscription list --limit 1000 --json id,resourceUrl) || die 1 "the subscription list read failed"
subs=${subs//$'\r'/}
urls=$(jq -c --arg re "$PR_URL" 'if type == "array" then
    [.[] | objects | .resourceUrl | strings | select(test($re))] | unique
  else error("not a list") end' <<<"$subs" 2>/dev/null) || die 1 "the subscription list did not read as a list"

total=$(jq length <<<"$urls" | tr -d '\r')
ended='[]'
for ((at = 0; at < total; at += BATCH)); do
  batch=$(jq -c --argjson at "$at" --argjson n "$BATCH" '.[$at:$at + $n]' <<<"$urls")
  vars='' fields='' args=() k=0
  while IFS= read -r url; do
    url=${url%$'\r'}
    vars+="\$u$k: URI!, "
    fields+=" s$k: resource(url: \$u$k) { ... on PullRequest { state } }"
    args+=(-f "u$k=$url")
    k=$((k + 1))
  done < <(jq -r '.[]' <<<"$batch")
  out=$(gh api graphql -f query="query(${vars%, }) {$fields }" "${args[@]}")
  rc=$?
  out=${out//$'\r'/}
  if ((rc != 0)); then
    jq -e '(.data | type) == "object"' <<<"$out" >/dev/null 2>&1 || die 1 "the pull request state read failed"
    printf 'terminal-pr-subscriptions: some pull request states did not read; their subscriptions are not printed\n' >&2
  fi
  ended=$(jq -c --argjson batch "$batch" --argjson acc "$ended" 'if (.data | type) == "object" then
      $acc + [.data | to_entries[] | select(.value.state? == "MERGED" or .value.state? == "CLOSED")
        | .key | ltrimstr("s") | tonumber | $batch[.] | strings]
    else error("no data") end' <<<"$out" 2>/dev/null) || die 1 "the pull request state read returned no data"
done

ids=$(jq -r --argjson ended "$ended" '.[] | objects
  | select((.resourceUrl | strings) as $u | $ended | any(. == $u)) | .id | strings' <<<"$subs")
ids=${ids//$'\r'/}
while IFS= read -r id; do
  [[ -n "$id" ]] || continue
  if [[ "$id" =~ ^[A-Za-z0-9_][A-Za-z0-9_-]*$ ]]; then
    printf '%s\n' "$id"
  else
    printf 'terminal-pr-subscriptions: skipped subscription ID %q: a literal delete command would misread it\n' "$id" >&2
  fi
done <<<"$ids"
exit 0
