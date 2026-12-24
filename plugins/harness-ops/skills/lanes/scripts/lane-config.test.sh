#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/lanes/scripts/lib/lane-config.sh plugins/harness-ops/skills/lanes/scripts/lane-launcher.sh plugins/harness-ops/skills/lanes/scripts/lib/lane-common.sh plugins/harness-ops/skills/lanes/scripts/lib/cli-probe.sh plugins/harness-ops/lib/plugin-data.sh plugins/harness-ops/lib/gh.sh

set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAUNCHER="$SCRIPT_DIR/lane-launcher.sh"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
export CLAUDE_PLUGIN_DATA="$TMP/harness-ops-test-data"

# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s\n      expected: %q\n      got:      %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

mkdir "$TMP/bin"
cat >"$TMP/bin/claude" <<'STUB'
#!/usr/bin/env bash
if [[ "$1" == --version ]]; then echo "2.1.358 (Claude Code)"; else echo "no hooks module to load"; fi
STUB
chmod +x "$TMP/bin/claude"

CONFIG="$TMP/lanes.json"
echo '[]' >"$TMP/agents.json"
lane_status() {
  printf '%s\n' "$1" >"$CONFIG"
  PATH="$TMP/bin:$PATH" bash "$LAUNCHER" status --repo "$TMP" --config "$CONFIG" --agents-json "$TMP/agents.json" 2>&1
}

out="$(lane_status '{"lanes":[
  {"name":"work","prompt":"work.md","effort":"high","profile":"build"},
  {"name":"decide","prompt":"decide.md","effort":"high"}]}')"
assert_eq "a leftover profile key exits 0" 0 "$?"
assert_contains "a leftover profile key is warned about with the file, lane, key and value" "$out" \
  "WARNING: $CONFIG: lane 'work': profile \"build\" is no longer read"
assert_contains "the profile warning names the replacement" "$out" "set enabledPlugins in the lane's settings"
assert_contains "the profile warning covers scheduled lanes" "$out" "rerun print-schedule --write-script"
assert_eq "only the lane with the key is warned about" 1 "$(grep -c 'is no longer read' <<<"$out")"

out="$(lane_status '{"lanes":[{"name":"work","prompt":"work.md","effort":"high","profile":null}]}')"
assert_eq "a null profile exits 0" 0 "$?"
assert_not_contains "a null profile gets no warning" "$out" "is no longer read"

out="$(lane_status '{"lanes":[]}')"
assert_eq "a config with no lanes exits 3" 3 "$?"
assert_contains "a config with no lanes says so" "$out" "lane config has no lanes: $CONFIG"

out="$(lane_status '{')"
assert_eq "a config that is not JSON exits 3" 3 "$?"
assert_contains "a config that is not JSON says so" "$out" "lane config is not valid JSON: $CONFIG"

if ((FAILED)); then
  printf 'lane-config.test: FAIL — %d case(s) failed\n' "$FAILED" >&2
  exit 1
fi
printf 'lane-config.test: PASS — %d cases\n' "$CASE_NUM"
