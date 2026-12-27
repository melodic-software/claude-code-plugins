#!/usr/bin/env bash
# test-scope: plugins/knowledge/scripts/run-extraction-tests.sh plugins/knowledge/skills/course-digest/scripts/run-tests.sh plugins/knowledge/skills/video-digest/scripts/run-tests.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="${SCRIPT_DIR%/scripts}"
RUNNER="$SCRIPT_DIR/run-extraction-tests.sh"
COURSE_WRAPPER="$PLUGIN_ROOT/skills/course-digest/scripts/run-tests.sh"
VIDEO_WRAPPER="$PLUGIN_ROOT/skills/video-digest/scripts/run-tests.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
FAILED=0

pass() { printf 'PASS: %s\n' "$1"; }
fail() {
  FAILED=$((FAILED + 1))
  printf 'FAIL: %s\n' "$1" >&2
}

BIN="$TMP/bin"
mkdir -p "$BIN"
LOG="$TMP/npm.log"
cat >"$BIN/npm" <<'EOF'
#!/usr/bin/env bash
printf '%s|%s\n' "$PWD" "$*" >>"$TEST_NPM_LOG"
EOF
chmod +x "$BIN/npm"

out="$(bash "$RUNNER" 2>&1)"
rc=$?
if [[ $rc -eq 2 && "$out" == *"--skill <name> is required"* ]]; then
  pass "missing --skill exits 2"
else
  fail "missing --skill: rc=$rc out=$out"
fi

out="$(bash "$RUNNER" --skill nonexistent 2>&1)"
rc=$?
if [[ $rc -eq 2 && "$out" == *"extraction directory not found"* ]]; then
  pass "unknown skill exits 2"
else
  fail "unknown skill: rc=$rc out=$out"
fi

out="$(bash "$COURSE_WRAPPER" --help 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == *"usage: run-tests.sh"* ]]; then
  pass "course-digest --help exits 0 with usage"
else
  fail "course-digest --help: rc=$rc out=$out"
fi

out="$(bash "$VIDEO_WRAPPER" bogus 2>&1)"
rc=$?
if [[ $rc -eq 2 && "$out" == *"unknown subcommand 'bogus'"* ]]; then
  pass "video-digest unknown subcommand exits 2"
else
  fail "video-digest unknown subcommand: rc=$rc out=$out"
fi

: >"$LOG"
PATH="$BIN:$PATH" TEST_NPM_LOG="$LOG" bash "$COURSE_WRAPPER" all
rc=$?
expected_course="$(cd "$PLUGIN_ROOT/skills/course-digest/extraction" && pwd)"
got="$(cat "$LOG")"
want="$(printf '%s|ci\n%s|run build\n%s|test' "$expected_course" "$expected_course" "$expected_course")"
if [[ $rc -eq 0 && "$got" == "$want" ]]; then
  pass "course-digest all runs ci, build, test in course-digest/extraction"
else
  fail "course-digest all: rc=$rc got=[$got]"
fi

: >"$LOG"
PATH="$BIN:$PATH" TEST_NPM_LOG="$LOG" bash "$VIDEO_WRAPPER" test
rc=$?
expected_video="$(cd "$PLUGIN_ROOT/skills/video-digest/extraction" && pwd)"
got="$(cat "$LOG")"
if [[ $rc -eq 0 && "$got" == "${expected_video}|test" ]]; then
  pass "video-digest test runs npm test in video-digest/extraction"
else
  fail "video-digest test: rc=$rc got=[$got]"
fi

((FAILED == 0)) || exit 1
echo "all passed"
