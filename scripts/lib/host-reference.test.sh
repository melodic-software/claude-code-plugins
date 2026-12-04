#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=host-reference.sh
. "$SELF_DIR/host-reference.sh"
# shellcheck source=test-harness.sh
. "$SELF_DIR/test-harness.sh"

if [[ "$(host_reference::scale 3000 50)" == 1500 && "$(host_reference::scale 3000 333)" == 3000 ]]; then
  ok "the budget scales down on a faster host and never exceeds the desk budget"
else
  fail "want 1500 for a 50 ms reference and 3000 for 333 ms, got $(host_reference::scale 3000 50) and $(host_reference::scale 3000 333)"
fi

test_harness::report
