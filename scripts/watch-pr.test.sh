#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/watch-pr.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

FAILED=0
CASE_NUM=0
pass() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'PASS: %s\n' "$1"
}
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n  detail: %s\n' "$1" "$2" >&2
}
assert_exit() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected exit $2, got $3"; fi
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "expected [$3] in [$2]" ;;
  esac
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

ARGS_FILE="$TEST_TMPDIR/args1"
WATCH_PR_MONITOR_POLL="$STUB_POLL" STUB_ARGS_FILE="$ARGS_FILE" XDG_CACHE_HOME="$TEST_TMPDIR/cache" \
  bash "$SCRIPT" 42
assert_exit "positional PR number exits 0" 0 "$?"
got=$(cat "$ARGS_FILE")
assert_contains "positional PR forwards --pr 42" "$got" "--pr 42"
assert_contains "default adds --until-settled" "$got" "--until-settled"
assert_contains "default adds --cache-dir" "$got" "--cache-dir $TEST_TMPDIR/cache/claude-code-plugins/monitor-poll"
assert_contains "default adds --checkout" "$got" "--checkout "

ARGS_FILE="$TEST_TMPDIR/args2"
WATCH_PR_MONITOR_POLL="$STUB_POLL" STUB_ARGS_FILE="$ARGS_FILE" XDG_CACHE_HOME="$TEST_TMPDIR/cache" \
  bash "$SCRIPT" --pr 99 --repo acme/app --no-events --once
assert_exit "explicit flags exit 0" 0 "$?"
got=$(cat "$ARGS_FILE")
assert_contains "explicit --pr forwarded" "$got" "--pr 99"
assert_contains "explicit --repo forwarded" "$got" "--repo acme/app"
assert_contains "explicit --no-events forwarded" "$got" "--no-events"
assert_contains "explicit --once forwarded" "$got" "--once"
case "$got" in
  *"--until-settled"*) fail "--once suppresses default --until-settled" "got: $got" ;;
  *) pass "--once suppresses default --until-settled" ;;
esac
case "$got" in
  *"--checkout"*) fail "--repo suppresses default --checkout" "got: $got" ;;
  *) pass "--repo suppresses default --checkout" ;;
esac

bash "$SCRIPT" >/dev/null 2>&1
assert_exit "no PR exits 2" 2 "$?"

bash "$SCRIPT" not-a-number >/dev/null 2>&1
assert_exit "non-numeric positional arg exits 2" 2 "$?"

for option in --pr --snapshot --checkout --repo --cache-dir --interval --safety-interval --baseline; do
  got=$(bash "$SCRIPT" "$option" 2>&1)
  assert_exit "$option without a value exits 2" 2 "$?"
  assert_contains "$option without a value is named" "$got" "watch-pr: $option requires a value"
done

if [[ "$FAILED" -eq 0 ]]; then
  printf '\nAll %d checks passed.\n' "$CASE_NUM"
  exit 0
fi
printf '\n%d/%d checks failed.\n' "$FAILED" "$CASE_NUM" >&2
exit 1
