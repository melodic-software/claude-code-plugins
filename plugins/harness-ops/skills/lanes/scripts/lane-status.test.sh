#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/lanes/scripts/lane-launcher.sh plugins/harness-ops/skills/lanes/scripts/lib/lane-status.sh lib/report-harness-problem.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_CODE_EFFORT_LEVEL
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_LIB="${SCRIPT_DIR%/*/*/*}/lib"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
export CLAUDE_PLUGIN_DATA="$TMP/data"

# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "$PLUGIN_LIB/test-helpers.sh"

REPO="$TMP/repo"
CONFIG="$REPO/.work/lanes/lanes.json"
mkdir -p "$REPO/.work/lanes" "$TMP/bin"
git -C "$REPO" init -q
printf 'You are a lane.\n' >"$REPO/.work/lanes/lane.md"
cat >"$CONFIG" <<'JSON'
{ "prompt_dir": ".work/lanes", "lanes": [
  { "name": "work", "prompt": "lane.md", "stage": "work-items:work-loop" },
  { "name": "decide", "prompt": "lane.md" } ] }
JSON
printf '[]\n' >"$TMP/agents.json"
printf '#!/usr/bin/env bash\n[[ "$1" != "--version" ]] || echo "2.1.220 (Claude Code)"\n' >"$TMP/bin/claude"
chmod +x "$TMP/bin/claude"

lane_status() {
  PATH="$TMP/bin:$PATH" bash "$SCRIPT_DIR/lane-launcher.sh" status \
    --repo "$REPO" --config "$CONFIG" --agents-json "$TMP/agents.json" 2>&1
}
record_problem() {
  bash "$PLUGIN_LIB/report-harness-problem.sh" --root "$REPO" --lane "$1" --kind other --summary x "${@:2}" >/dev/null
}

out="$(lane_status)"
assert_contains "status lists the configured lanes" "$out" "decide"
assert_not_contains "status prints no problem count when none is recorded" "$out" "problems:"

record_problem other-loop
assert_not_contains "another lane's problems are not counted" "$(lane_status)" "problems:"

record_problem work
record_problem work-loop --bridge-findings-buffer
record_problem decide
assert_eq "status counts what each lane recorded under its own name or its loop's" \
  "work 2 decide 1 " \
  "$(lane_status | awk '$1 == "work" || $1 == "decide" { lane = $1 } $1 == "problems:" { printf "%s %s ", lane, $2 }')"

if ((FAILED)); then
  printf 'lane-status.test: FAIL — %d case(s) failed\n' "$FAILED" >&2
  exit 1
fi
printf 'lane-status.test: PASS — %d cases\n' "$CASE_NUM"
