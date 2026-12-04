#!/usr/bin/env bash
# test-scope: plugins/spelling/prerequisites.json
set -uo pipefail

MANIFEST="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/prerequisites.json"

command -v jq >/dev/null 2>&1 || {
  echo "SKIP: jq not on PATH -- spelling prerequisites tests skipped"
  exit 0
}

PASS=0
FAIL=0
expect() {
  if [[ "$2" == "$3" ]]; then
    echo "ok: $1"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $1: want [$2] got [$3]" >&2
    FAIL=$((FAIL + 1))
  fi
}

expect "manifest: declares exactly typos and node" "typos,node" \
  "$(jq -r '.requires | map(.id) | join(",")' "$MANIFEST" | tr -d '\r')"
expect "manifest: typos carries no when, since the lint entry runs without a typos config too" "false" \
  "$(jq -r '.requires[] | select(.id == "typos") | has("when")' "$MANIFEST" | tr -d '\r')"
expect "manifest: session_probe is gated on SPELLING_ENABLED" "SPELLING_ENABLED" \
  "$(jq -r '.session_probe.run_if_unset_or_true' "$MANIFEST" | tr -d '\r')"

echo "spelling prerequisites: $PASS passed, $FAIL failed"
((FAIL == 0))
