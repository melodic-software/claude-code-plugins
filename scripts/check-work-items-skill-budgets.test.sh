#!/usr/bin/env bash
# test-scope: plugins/work-items/skills/triage/SKILL.md
# test-scope: plugins/work-items/skills/work/SKILL.md
# test-scope: plugins/work-items/skills/work-loop/SKILL.md
# test-scope: plugins/work-items/skills/decompose/SKILL.md
# test-scope: plugins/work-items/skills/morning-brief/SKILL.md
# test-scope: plugins/work-items/skills/attend-queue/SKILL.md
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="$(cd "$SELF_DIR/.." && pwd)" || exit 2
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh" || exit 2

check_budget() {
  local rel="$1" max_bytes="$2"
  local path="$ROOT/$rel"
  if [[ ! -f "$path" ]]; then
    bad "$rel exists" "missing $path"
    return
  fi
  local bytes
  bytes="$(wc -c <"$path" | tr -d '[:space:]')"
  if ((bytes <= max_bytes)); then
    ok "$rel (${bytes} B <= ${max_bytes} B)"
  else
    bad "$rel ceiling" "${bytes} B > ${max_bytes} B"
  fi
}

check_contains() {
  local rel="$1" needle="$2" label="$3"
  local path="$ROOT/$rel"
  if grep -Fq -- "$needle" "$path"; then
    ok "$rel keeps $label"
  else
    bad "$rel missing $label" "expected substring: $needle"
  fi
}

check_budget "plugins/work-items/skills/triage/SKILL.md" 31000
check_budget "plugins/work-items/skills/work/SKILL.md" 22500
check_budget "plugins/work-items/skills/work-loop/SKILL.md" 24000
check_budget "plugins/work-items/skills/decompose/SKILL.md" 18000
check_budget "plugins/work-items/skills/morning-brief/SKILL.md" 15500
check_budget "plugins/work-items/skills/attend-queue/SKILL.md" 18000

check_contains "plugins/work-items/skills/triage/SKILL.md" '<!-- work-items:objection-window until=<UTC> -->' "objection-window marker"
check_contains "plugins/work-items/skills/triage/SKILL.md" '<!-- autonomy:signal:v1 -->' "signal provenance marker"
check_contains "plugins/work-items/skills/triage/SKILL.md" 'Decision defaulted: X — veto before merge' "decision-defaulted comment shape"
check_contains "plugins/work-items/skills/triage/SKILL.md" 'resolve-convention-home.sh' "convention home resolver"
check_contains "plugins/work-items/skills/triage/SKILL.md" 'parse-concern-value.sh' "concern parser"

check_contains "plugins/work-items/skills/work/SKILL.md" 'bug_path.fix_gate' "bug fix gate config"
check_contains "plugins/work-items/skills/work/SKILL.md" 'merge-hold.sh' "human merge hold helper"
check_contains "plugins/work-items/skills/work/SKILL.md" 'lane-push.sh' "lane identity push helper"
check_contains "plugins/work-items/skills/work/SKILL.md" '--disable-auto' "auto-merge disable safety rule"
check_contains "plugins/work-items/skills/work/SKILL.md" 'get-statuses --field Priority' "Priority field lookup"

check_contains "plugins/work-items/skills/work-loop/SKILL.md" 'lane-telemetry-upsert.sh' "telemetry upsert helper"
check_contains "plugins/work-items/skills/work-loop/SKILL.md" 'LOOP_LANE_RATE_LIMIT_PAUSE=1' "opt-in rate-limit pause env"
check_contains "plugins/work-items/skills/work-loop/SKILL.md" '.claude/lane-escalations/' "escalation record write path"
check_contains "plugins/work-items/skills/work-loop/SKILL.md" 'label-provenance' "labeler provenance gate"

check_contains "plugins/work-items/skills/decompose/SKILL.md" '<!-- work-items:born-triaged -->' "born-triaged marker"
check_contains "plugins/work-items/skills/decompose/SKILL.md" '(passes at base; kept: <reason>)' "base-commit kept reason format"
check_contains "plugins/work-items/skills/decompose/SKILL.md" 'wayfind-labels' "Source map label validation"

check_contains "plugins/work-items/skills/morning-brief/SKILL.md" 'build-brief-view.mjs' "brief HTML builder script"
check_contains "plugins/work-items/skills/morning-brief/SKILL.md" 'A team file never publishes.' "team-file-never-publishes rule"
check_contains "plugins/work-items/skills/morning-brief/SKILL.md" '/source-control:babysit-prs' "babysit-prs handoff"
check_contains "plugins/work-items/skills/morning-brief/SKILL.md" '/harness-ops:observability' "observability handoff"

check_contains "plugins/work-items/skills/attend-queue/SKILL.md" 'babysit-merge-demotion' "post-merge demotion marker"
check_contains "plugins/work-items/skills/attend-queue/SKILL.md" 'post-merge-failure' "post-merge failure marker"
check_contains "plugins/work-items/skills/attend-queue/SKILL.md" 'Brief before asking' "brief-before-ask discipline"

test_harness::report
