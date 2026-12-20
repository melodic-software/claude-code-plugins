#!/usr/bin/env bash
set -u
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/../../.." && pwd)
surface_events="$root/plugins/planning/skills/interview/context/surface-events.md"
surface_verification="$root/plugins/planning/skills/interview/context/surface-verification.md"
lane_page="$root/plugins/planning/skills/interview/context/lane-page.md"
loop_decision_tree="$root/plugins/planning/skills/interview/context/loop-decision-tree.md"
fail=0
need() {
  local label=$1 file=$2 phrase=$3
  if grep -qF "$phrase" "$file"; then
    echo "ok: $label"
  else
    echo "FAIL: $label"
    fail=1
  fi
}
need "R-K requires a same-wake mirror" "$surface_verification" \
  "| R-K | When the session records or revises a ledger decision, mirror it onto the page with \`record-terminal\` in the same wake | skill |"
need "op table covers a session-recorded decision" "$surface_events" \
  "Mirror a terminal answer or a session-recorded decision"
need "lane-page.md mirrors a session-recorded decision" "$lane_page" \
  "A decision this session records or revises in the ledger is mirrored the same way."
need "loop-decision-tree.md mirrors a session-recorded decision" "$loop_decision_tree" \
  "and so is a decision this session records or revises in the ledger."
exit "$fail"
