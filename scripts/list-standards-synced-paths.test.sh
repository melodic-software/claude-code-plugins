#!/usr/bin/env bash
# test-scope: scripts/list-standards-synced-paths.sh scripts/lib/standards-cache.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/list-standards-synced-paths.sh"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$ROOT/scripts/lib/fixture-tree.sh"

standards=""
fixture_tree::build standards --label standards-synced-paths
mkdir -p "$standards/distribution"

expect() {
  local label="$1" want_rc="$2" want_text="$3" out rc
  out="$(STANDARDS_DIR="$standards" bash "$SCRIPT" 2>&1)" && rc=0 || rc=$?
  if [[ "$rc" -eq "$want_rc" && "$out" == *"$want_text"* ]]; then
    ok "$label"
  else
    fail "$label: rc=$rc out='$out'"
  fi
}

expect "a checkout with no index exits 2" 2 "found no melodic-software/standards checkout"

printf '{"targets":{"melodic-software/other":["a.yml"]}}\n' >"$standards/distribution/dest-paths.json"
expect "an index without this repository exits 2" 2 "lists no paths for melodic-software/claude-code-plugins"

printf '{"targets":{"melodic-software/other":["a.yml"],"melodic-software/claude-code-plugins":["b.yml","c.yml"]}}\n' \
  >"$standards/distribution/dest-paths.json"
expect "this repository's paths print one to a line" 0 $'b.yml\nc.yml'

test_harness::report
