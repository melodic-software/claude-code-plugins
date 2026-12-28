#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$SELF_DIR/../../.." && pwd)"
SCRIPT="$SELF_DIR/shard-toolchains.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

run_case() {
  local name="$1" suites="$2" per="$3" max="$4" exp_list="$5" exp_needs="$6"
  local out="$TMP/out"
  : >"$out"
  SUITES="$suites" PER_SHARD="$per" MAX_SHARDS="$max" SECONDS_LIST="$TMP/seconds.txt" GITHUB_OUTPUT="$out" \
    bash "$SCRIPT"
  local rc=$?
  if [[ "$rc" -ne 0 ]]; then
    bad "$name" "exit $rc"
    return
  fi
  local got_list got_needs
  got_list="$(sed -n 's/^list=//p' "$out")"
  got_needs="$(sed -n 's/^needs=//p' "$out")"
  if [[ "$got_list" == "$exp_list" && "$got_needs" == "$exp_needs" ]]; then
    ok "$name"
  else
    bad "$name" "expected list=$exp_list needs=$exp_needs, got list=$got_list needs=$got_needs"
  fi
}

printf '%s\n' \
  "plugins/animation/anim.test.sh 90" \
  "plugins/harness-ops/skills/inventory/inv.test.sh 60" \
  "plugins/testing/skills/check-visual-parity/v.test.sh 40" \
  "plugins/harness-ops/db.test.sh 30" \
  "plugins/guardrails/git-hooks/lefthook-remote.test.sh 20" \
  "plugins/playwright/skills/demo-video/scripts/demo-video.test.sh 10" \
  "lib/media-render/media-render.test.sh 5" \
  "plugins/explainer-video/scripts/test_explainer_video_stills.py 4" \
  "plugins/architecture/scripts/deepening-report-browser.test.sh 3" \
  >"$TMP/seconds.txt"

run_case "empty suites produces non-empty none sentinel partition and empty needs" '[]' 4 16 '["none"]' '{}'

run_case "single partition combines all matching toolchains in canonical order" \
  '["plugins/harness-ops/skills/inventory/inv.test.sh","plugins/animation/anim.test.sh"]' \
  4 16 '["scope-1"]' '{"scope-1":"animation duckdb"}'

run_case "the default fits four suites in one partition" \
  '["a.test.sh","b.test.sh","c.test.sh","d.test.sh"]' \
  '' '' '["scope-1"]' '{"scope-1":""}'

run_case "the default starts a second partition at five suites" \
  '["plugins/planning/shared/tests/ui-e.test.sh","plugins/planning/shared/tests/ui-f.test.sh","a.test.sh","b.test.sh","c.test.sh"]' \
  '' '' '["scope-1","scope-2"]' '{"scope-1":"browser","scope-2":"browser"}'

run_case "multi-partition balances toolchains by suite-seconds using LPT bin-packing" \
  '["lib/media-render/media-render.test.sh","plugins/animation/anim.test.sh","plugins/harness-ops/skills/inventory/inv.test.sh","plugins/guardrails/git-hooks/lefthook-remote.test.sh"]' \
  2 12 '["scope-1","scope-2"]' '{"scope-1":"animation","scope-2":"duckdb lefthook mediarender"}'

run_case "unlisted suites use positive default weight instead of stacking on one partition" \
  '["plugins/testing/skills/check-visual-parity/v.test.sh","suites/unlisted-1.test.sh","plugins/unlisted/git-hooks/lefthook-remote.test.sh","suites/unlisted-3.test.sh","plugins/planning/shared/tests/ui-a.test.sh"]' \
  3 12 '["scope-1","scope-2"]' '{"scope-1":"visualcheck browser","scope-2":"lefthook"}'

run_case "python stills suite and browser suite map to mediarender and browser" \
  '["plugins/explainer-video/scripts/test_explainer_video_stills.py","plugins/architecture/scripts/deepening-report-browser.test.sh"]' \
  1 12 '["scope-1","scope-2"]' '{"scope-1":"mediarender","scope-2":"browser"}'

run_case "demovideo and visualcheck suites map cleanly" \
  '["plugins/playwright/skills/demo-video/scripts/demo-video.test.sh","plugins/testing/skills/check-visual-parity/v.test.sh"]' \
  4 16 '["scope-1"]' '{"scope-1":"visualcheck demovideo"}'

run_case "the ui-defects harness brings its packages and Chromium" \
  '["plugins/testing/evals/ui-defects/harness/harness.test.sh"]' \
  4 16 '["scope-1"]' '{"scope-1":"browser uidefects"}'

test_harness::report
