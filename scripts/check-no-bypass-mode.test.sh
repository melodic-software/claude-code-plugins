#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT_SRC="$SCRIPT_DIR/check-no-bypass-mode.sh"

# shellcheck source=lib/test-harness.sh
. "$SCRIPT_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SCRIPT_DIR/lib/fixture-tree.sh"

WORKFLOW=.github/workflows/lane.yml
ACTION=.github/actions/run-lane/action.yml
SCRIPT=.github/scripts/lane/run.sh
PROMPT=prompts/loops/lane.md

mk_tree() {
  local dir
  fixture_tree::build "$1" --sut "$SUT_SRC" --label no-bypass-mode || return 1
  dir="${!1}"
  mkdir -p "$dir/.github/workflows" "$dir/.github/actions/run-lane" "$dir/.github/scripts/lane/fixtures" \
    "$dir/prompts/loops" "$dir/docs"
  printf 'on: pull_request\njobs:\n  lane:\n    runs-on: ubuntu-24.04\n    steps:\n      - run: claude -p "x" --permission-mode auto\n' >"$dir/$WORKFLOW"
  printf 'runs:\n  using: composite\n  steps:\n    - run: echo hi\n      shell: bash\n' >"$dir/$ACTION"
  printf '#!/usr/bin/env bash\nclaude -p task --permission-mode dontAsk\n' >"$dir/$SCRIPT"
  printf '# Lane prompt\n\nWork the queue.\n' >"$dir/$PROMPT"
  printf 'for mode in bypassPermissions auto; do :; done\n' >"$dir/.github/scripts/lane/run.test.sh"
  printf '{"permissionMode":"bypassPermissions"}\n' >"$dir/.github/scripts/lane/fixtures/init.json"
  printf 'Never use --dangerously-skip-permissions or bypassPermissions.\n' >"$dir/docs/rule.md"
}

run_case() { test_harness::check_case mk_tree check-no-bypass-mode.sh "$@"; }

MSG="names bypass mode"

run_case "lane permission modes pass; tests, fixtures and docs are out of scope" 0 ":" \
  "no workflow, action, CI script or prompt names bypass mode"

run_case "the skip-permissions flag in a workflow fails" 1 \
  "printf '      - run: claude -p x --dangerously-skip-permissions\n' >>$WORKFLOW" \
  "$WORKFLOW:7: $MSG"

run_case "bypassPermissions in an action fails" 1 \
  "printf '      env:\n        MODE: bypassPermissions\n' >>$ACTION" \
  "$ACTION:7: $MSG"

run_case "the allow-skip flag in a CI script fails" 1 \
  "printf 'claude -p x --allow-dangerously-skip-permissions\n' >>$SCRIPT" \
  "$SCRIPT:3: $MSG"

run_case "bypass mode in a lane prompt fails" 1 \
  "printf 'Run with --permission-mode bypassPermissions.\n' >>$PROMPT" \
  "$PROMPT:4: $MSG"

run_case "bypass mode in a .github/prompts lane prompt fails" 1 \
  "mkdir -p .github/prompts && printf 'Use bypassPermissions.\n' >.github/prompts/triage.md" \
  ".github/prompts/triage.md:1: $MSG"

run_case "a workflow named like a test is still scanned" 1 \
  "printf 'jobs:\n  x:\n    steps:\n      - run: claude --dangerously-skip-permissions\n' >.github/workflows/lane.test.yml" \
  ".github/workflows/lane.test.yml:4: $MSG"

run_case "bypass mode in a lane launcher fails" 1 \
  "mkdir -p plugins/harness-ops/skills/lanes/scripts && printf 'LANE_FLAGS=(--permission-mode bypassPermissions)\n' >plugins/harness-ops/skills/lanes/scripts/lane-launcher.sh" \
  "plugins/harness-ops/skills/lanes/scripts/lane-launcher.sh:1: $MSG"

run_case "bypass mode in the lane config fails" 1 \
  "printf '{\"mode\": \"bypassPermissions\"}\n' >.github/automation-lanes.json" \
  ".github/automation-lanes.json:1: $MSG"

run_case "a test_ file outside workflows stays out of scope" 0 \
  "printf 'MODE = \"bypassPermissions\"\n' >.github/scripts/lane/test_modes.py" \
  "no workflow, action, CI script or prompt names bypass mode"

run_case "no scanned directory at all exits 2" 2 \
  "rm -rf .github prompts" \
  "none of .github/workflows"

tree=""
if mk_tree tree; then
  printf '    MODE: bypassPermissions\n' >>"$tree/$ACTION"
  test_harness::assert_discover_quiet "$tree/scripts/check-no-bypass-mode.sh"
else
  fail "discover mode: fixture build failed"
fi

test_harness::assert_unknown_mode "$SUT_SRC"

test_harness::report
