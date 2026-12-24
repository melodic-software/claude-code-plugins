#!/usr/bin/env bash
# test-scope: scripts/plugin-bundles.d/contracts.txt
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/watch-pr.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=lib/test-harness.sh
. "$SCRIPT_DIR/lib/test-harness.sh"

assert_exit() {
  if [[ "$2" == "$3" ]]; then ok "$1"; else bad "$1" "expected exit $2, got $3"; fi
}
assert_contains() {
  if [[ "$2" == *"$3"* ]]; then ok "$1"; else bad "$1" "expected [$3] in [$2]"; fi
}
assert_not_contains() {
  if [[ "$2" == *"$3"* ]]; then bad "$1" "unexpected [$3] in [$2]"; else ok "$1"; fi
}

out=$(bash "$SCRIPT" --help 2>&1)
assert_exit "--help exits 0" 0 "$?"
assert_contains "--help prints usage" "$out" "Usage:"
assert_contains "--help mentions --until-settled" "$out" "--until-settled"

STUB_POLL="$TEST_TMPDIR/monitor-poll.sh"
cat >"$STUB_POLL" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >"${STUB_ARGS_FILE:?}"
EOF
chmod +x "$STUB_POLL"

run_watch() {
  local args_file="$1"
  shift
  WATCH_PR_MONITOR_POLL="$STUB_POLL" STUB_ARGS_FILE="$args_file" XDG_CACHE_HOME="$TEST_TMPDIR/cache" \
    bash "$SCRIPT" "$@"
}

run_watch "$TEST_TMPDIR/args1" 42
assert_exit "positional PR number exits 0" 0 "$?"
got=$(cat "$TEST_TMPDIR/args1")
assert_contains "positional PR forwards --pr 42" "$got" "--pr 42"
assert_contains "default adds --until-settled" "$got" "--until-settled"
assert_contains "default adds --cache-dir" "$got" "--cache-dir $TEST_TMPDIR/cache/claude-code-plugins/monitor-poll"
assert_contains "default adds --checkout" "$got" "--checkout "

run_watch "$TEST_TMPDIR/args2" --pr 99 --repo acme/app --no-events --once
assert_exit "explicit flags exit 0" 0 "$?"
got=$(cat "$TEST_TMPDIR/args2")
assert_contains "explicit --pr forwarded" "$got" "--pr 99"
assert_contains "explicit --repo forwarded" "$got" "--repo acme/app"
assert_contains "explicit --no-events forwarded" "$got" "--no-events"
assert_contains "explicit --once forwarded" "$got" "--once"
assert_not_contains "--once suppresses default --until-settled" "$got" "--until-settled"
assert_not_contains "--repo suppresses default --checkout" "$got" "--checkout"

bash "$SCRIPT" >/dev/null 2>&1
assert_exit "no PR exits 2" 2 "$?"

bash "$SCRIPT" not-a-number >/dev/null 2>&1
assert_exit "non-numeric positional arg exits 2" 2 "$?"

for option in --pr --snapshot --checkout --repo --cache-dir --interval --safety-interval --baseline; do
  got=$(bash "$SCRIPT" "$option" 2>&1)
  assert_exit "$option without a value exits 2" 2 "$?"
  assert_contains "$option without a value is named" "$got" "watch-pr: $option requires a value"
done

resolved_poll="$(bash "$SCRIPT_DIR/ensure-assembled-plugins.sh" --resolve plugins/source-control/skills/pull-request/scripts/monitor-poll.sh)"
resolved_plugin_root="$(cd "$(dirname "$resolved_poll")/../../.." && pwd)"
if [[ -f "$resolved_poll" && -f "$resolved_plugin_root/lib/gh-reads-checks.sh" && -f "$resolved_plugin_root/lib/check-rollup.jq" && -f "$(dirname "$resolved_poll")/pr-verify-run.jq" ]]; then
  ok "default assembled monitor-poll.sh tree contains lib/gh-reads-checks.sh, lib/check-rollup.jq, and pr-verify-run.jq"
else
  bad "default assembled monitor-poll.sh tree missing bundled helpers" "resolved_poll=$resolved_poll root=$resolved_plugin_root"
fi

out="$(env -u WATCH_PR_MONITOR_POLL bash "$SCRIPT" 42 --interval not-a-number 2>&1)"
rc=$?
if ((rc != 0)) && [[ "$out" != *"No such file or directory"* && "$out" != *"failed to resolve assembled"* ]]; then
  ok "default unstubbed watch-pr.sh executes assembled monitor-poll.sh"
else
  bad "default unstubbed watch-pr.sh failed before monitor-poll" "rc=$rc out=$out"
fi

test_harness::report
