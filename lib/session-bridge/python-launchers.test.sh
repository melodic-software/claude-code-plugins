#!/usr/bin/env bash
# test-scope: lib/session-bridge/view-bridge.sh lib/ui-feedback/notes-bridge.sh plugins/planning/surface/round.sh plugins/planning/shared/share.sh scripts/lib/python-stub-test-helpers.sh
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)" || exit 2
# shellcheck source=../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh" || exit 2
# shellcheck source=../../scripts/lib/python-stub-test-helpers.sh
. "$ROOT/scripts/lib/python-stub-test-helpers.sh" || exit 2

dirname_bin="$(command -v dirname)" || exit 2
tmp="$(mktemp -d)" || exit 2
trap 'rm -rf "$tmp"' EXIT

stub_path() {
  mkdir -p "$1" && ln -s "$dirname_bin" "$1/dirname"
}

stub_path "$tmp/none"
stub_path "$tmp/old"
stub_python "$tmp/old/python3" "3, 9"
stub_python "$tmp/old/python" "2, 7"
stub_path "$tmp/second"
stub_python "$tmp/second/python3" "3, 9"
stub_python "$tmp/second/python" "3, 10"

expect() {
  local name="$1" path="$2" launcher="$3" want_rc="$4" out rc
  shift 4
  out="$(PATH="$path" "$BASH" "$launcher" status 2>&1)"
  rc=$?
  for want in "$@"; do
    if ((rc != want_rc)) || [[ "$out" != *"$want"* ]]; then
      bad "$name" "want exit $want_rc and '$want'; got exit $rc: $out"
      return
    fi
  done
  ok "$name"
}

for launcher in lib/session-bridge/view-bridge.sh lib/ui-feedback/notes-bridge.sh plugins/planning/surface/round.sh plugins/planning/shared/share.sh; do
  engine="$(basename "$launcher" .sh)"
  engine="${engine//-/_}.py"
  expect "$launcher refuses an older Python and names both versions" "$tmp/old" "$ROOT/$launcher" 2 \
    "missing prerequisite: python3 3.10 or later" "$tmp/old/python3 is Python 3.9" "https://www.python.org/downloads/"
  expect "$launcher skips an older python3 for a newer python" "$tmp/second" "$ROOT/$launcher" 0 \
    "ran python $engine status"
  expect "$launcher reports that no Python runs" "$tmp/none" "$ROOT/$launcher" 2 \
    "missing prerequisite: python3 3.10 or later (no python3 or python on PATH runs)"
done

test_harness::report
