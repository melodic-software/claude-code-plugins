#!/usr/bin/env bash
# test-scope: plugins/spelling/.claude-plugin/plugin.json plugins/spelling/prerequisites.json

set -uo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "$TEST_DIR/.." && pwd)"
MANIFEST="$PLUGIN_ROOT/prerequisites.json"
PLUGIN_JSON="$PLUGIN_ROOT/.claude-plugin/plugin.json"

command -v jq >/dev/null 2>&1 || {
  echo "SKIP: jq not on PATH -- spelling plugin tests skipped"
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

expect "the plugin ships no Claude Code hook rows" "absent" \
  "$([[ -e "$PLUGIN_ROOT/hooks/hooks.json" ]] && echo present || echo absent)"
expect "the plugin declares only the option the session probe reads" '["spelling_enabled"]' \
  "$(jq -c '.userConfig | keys' "$PLUGIN_JSON")"
expect "manifest: declares exactly typos and node" "typos,node" "$(jq -r '.requires | map(.id) | join(",")' "$MANIFEST")"
expect "manifest: typos carries no when, since the lint entry runs without a typos config too" "false" \
  "$(jq '.requires[] | select(.id == "typos") | has("when")' "$MANIFEST")"
expect "manifest: the session probe reports a missing typos (a hook: scope)" "hook:lint.sh" \
  "$(jq -r '.requires[] | select(.id == "typos") | .for | join(",")' "$MANIFEST")"
expect "manifest: session_probe is gated on SPELLING_ENABLED" "SPELLING_ENABLED" \
  "$(jq -r '.session_probe.run_if_unset_or_true' "$MANIFEST" | tr -d '\r')"

echo "spelling plugin: $PASS passed, $FAIL failed"
((FAIL == 0))
