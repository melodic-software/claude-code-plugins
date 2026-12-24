#!/usr/bin/env bash
# test-scope: scripts/check-changelog-parity.sh
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh" || exit 2

repo=""
fixture_tree::build repo --sut check-changelog-parity.sh --plugins --git
rm "$repo/scripts/lib/changelog-rendered-lines.awk"

for mode in --check --check-order "--check-preserved HEAD"; do
  read -ra args <<<"$mode"
  out="$(cd "$repo" && bash scripts/check-changelog-parity.sh "${args[@]}" 2>&1)" && rc=0 || rc=$?
  if [[ "$rc" -eq 2 && "$out" == *"no changelog was checked"* ]]; then
    ok "$mode without its scan program exits 2 instead of passing"
  else
    bad "$mode without its scan program exits 2 instead of passing" "rc=$rc out=$out"
  fi
done

test_harness::report
