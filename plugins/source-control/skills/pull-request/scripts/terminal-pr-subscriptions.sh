#!/usr/bin/env bash
# portability-scope: the GitHub implementation of the event-subscription prune; every read is a gh call.
set -uo pipefail
# shellcheck source=../../../lib/gh.sh
source "$(dirname "${BASH_SOURCE[0]}")/../../../lib/gh.sh"

usage() {
  cat <<'EOF'
terminal-pr-subscriptions.sh: print the ID of each gh event subscription on this account whose
resource is a github.com pull request that reads MERGED or CLOSED, one per line. It deletes nothing.

Usage:
  terminal-pr-subscriptions.sh

One gh event subscription list read, then one GraphQL read per 100 distinct pull requests. A
subscription on an open pull request, on any other resource, or on a pull request whose state did
not read is never printed.

Exit codes:
  0  read: the IDs printed, or none
  1  a read failed: nothing printed
  2  invalid argument
  5  prerequisite missing (gh, jq)
EOF
}

die() {
  printf 'terminal-pr-subscriptions: %s\n' "$2" >&2
  exit "$1"
}

case "${1:-}" in
  '') ;;
  -h | --help) usage && exit 0 ;;
  *) die 2 "unknown argument $(printf '%q' "$1") (use --help)" ;;
esac
gh_require 5
command -v jq >/dev/null 2>&1 || die 5 "jq not found on PATH"

BATCH=100
subs=$(gh event subscription list --limit 1000 --json id,resourceUrl) || die 1 "the subscription list read failed"
# The pattern admits no quote or backslash, so a URL goes into the query as a plain string.
urls=$(jq -ce '[.[].resourceUrl | select(test("^https://github\\.com/[A-Za-z0-9_-]+/[A-Za-z0-9._-]+/pull/[0-9]+$"))]
  | unique' <<<"$subs") || die 1 "the subscription list did not read as a list"
total=$(jq length <<<"$urls")
total=${total%$'\r'}

ended='[]'
for ((at = 0; at < total; at += BATCH)); do
  batch=$(jq -c ".[$at:$at + $BATCH]" <<<"$urls")
  fields=$(jq -r 'to_entries
    | map("s\(.key): resource(url: \"\(.value)\") { ... on PullRequest { state } }") | join(" ")' <<<"$batch")
  # gh exits 1 when errors come beside the data; the states that read still count.
  out=$(gh api graphql -f query="query { ${fields%$'\r'} }")
  ended=$(jq -ce --argjson batch "$batch" --argjson ended "$ended" '$ended
    + [.data | to_entries[] | select(.value.state? | IN("MERGED", "CLOSED")) | $batch[.key[1:] | tonumber]]' \
    <<<"$out" 2>/dev/null) || die 1 "the pull request state read failed"
done

# An agent pastes each ID into a delete command, so only a plain word prints.
jq -r --argjson ended "$ended" '.[] | select(.resourceUrl | IN($ended[])) | .id
  | select(test("^[A-Za-z0-9_][A-Za-z0-9_-]*$"))' <<<"$subs" | tr -d '\r'
