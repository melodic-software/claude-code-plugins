#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SEAM="$SCRIPT_DIR/gh.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=hook-test-helpers.sh
source "$SCRIPT_DIR/hook-test-helpers.sh"
for v in $(compgen -e GHX_); do unset "$v"; done
export RUNNER_TEMP="$TEST_TMPDIR"
export XDG_STATE_HOME="$TEST_TMPDIR/state"
export CLAUDE_PROJECT_DIR="$TEST_TMPDIR/project"
mkdir -p "$CLAUDE_PROJECT_DIR"

FAILING_PATH="$TEST_TMPDIR/failing"
EMPTY_PATH="$TEST_TMPDIR/empty"
mkdir -p "$FAILING_PATH" "$EMPTY_PATH"
printf '#!%s\nexit 97\n' "$BASH" >"$FAILING_PATH/gh"
chmod +x "$FAILING_PATH/gh"

NAMED="$TEST_TMPDIR/gh-wrapper"
cat >"$NAMED" <<EOF
#!$BASH
printf '%s\n' "\$*" >>"$TEST_TMPDIR/calls"
EOF
chmod +x "$NAMED"

PROBE="$TEST_TMPDIR/probe.sh"
cat >"$PROBE" <<'EOF'
seam="$1" action="$2"
shift 2
source "$seam"
case "$action" in
  call) gh "$@" ;;
  call-from)
    cd "$1" || exit 1
    shift
    gh "$@"
    ;;
  present) gh_present ;;
  event-types) printf '%s' "$GH_PR_EVENT_TYPES" ;;
  require)
    gh_require "$@"
    printf 'required-ok\n'
    ;;
esac
EOF

probe() {
  : >"$TEST_TMPDIR/calls"
  "$BASH" "$PROBE" "$SEAM" "$@"
}

out=$(GHX_BIN="$NAMED" PATH="$FAILING_PATH" probe call api repos/acme/app 2>&1)
assert_exit "GHX_BIN: the call succeeds while the gh on PATH fails" 0 "$?"
assert_silent "GHX_BIN: a command that exists prints no warning" "$out"
assert_eq "GHX_BIN: the named command gets the arguments" "api repos/acme/app" "$(cat "$TEST_TMPDIR/calls")"

: >"$TEST_TMPDIR/calls"
out=$(cd "$TEST_TMPDIR" && GHX_BIN="./${NAMED##*/}" PATH="$FAILING_PATH" \
  "$BASH" "$PROBE" "$SEAM" call-from "$EMPTY_PATH" api user 2>&1)
assert_exit "a relative GHX_BIN still routes after the script changes directory" 0 "$?"
assert_eq "a relative GHX_BIN: the named command gets the arguments" "api user" "$(cat "$TEST_TMPDIR/calls")"

out=$(GHX_BIN="$NAMED" PATH="$EMPTY_PATH" probe require 5 2>&1)
assert_exit "GHX_BIN: the presence check passes with no gh on PATH" 0 "$?"
assert_eq "GHX_BIN: the script goes on past the presence check" "required-ok" "$out"

out=$(PATH="$FAILING_PATH" probe call api user 2>&1)
assert_exit "unset GHX_BIN: the call reaches the gh on PATH" 97 "$?"

out=$(GHX_BIN="$TEST_TMPDIR/no-such-gh" PATH="$FAILING_PATH" probe call api user 2>&1)
assert_exit "GHX_BIN naming no command: the call falls back to the gh on PATH" 97 "$?"
assert_eq "GHX_BIN naming no command: one warning names the setting" \
  "gh-reads: GHX_BIN=$TEST_TMPDIR/no-such-gh is not an executable command; using gh" "$out"

PATH="$EMPTY_PATH" probe present
assert_exit "no gh anywhere: gh_present fails though gh is a function" 1 "$?"

out=$(PATH="$EMPTY_PATH" probe require 2>&1)
assert_exit "no gh anywhere: gh_require exits 5 by default" 5 "$?"
assert_eq "no gh anywhere: the exit message names the script and gh" "probe: gh not found on PATH" "$out"

out=$(GHX_BIN="$TEST_TMPDIR/no-such-gh" PATH="$EMPTY_PATH" probe require 4 2>/dev/null)
assert_exit "GHX_BIN naming no command and no gh on PATH: gh_require exits with the given code" 4 "$?"
assert_silent "the script stops at the presence check" "$out"

mkdir -p "$TEST_TMPDIR/recording"
git -C "$CLAUDE_PROJECT_DIR" init -q
cp "$NAMED" "$TEST_TMPDIR/recording/gh"
env -u RUNNER_TEMP PATH="$TEST_TMPDIR/recording:$PATH" "$BASH" "$PROBE" "$SEAM" call api repos/acme/app >/dev/null 2>&1
assert_eq "default-routes-reads: outside CI every call goes through gh-reads" \
  "api -i repos/acme/app" "$(cat "$TEST_TMPDIR/calls")"
printf '#!%s\nprintf "named %%s\\n" "$*" >>"%s/calls"\n' "$BASH" "$TEST_TMPDIR" >"$TEST_TMPDIR/named2"
chmod +x "$TEST_TMPDIR/named2"
: >"$TEST_TMPDIR/calls"
env -u RUNNER_TEMP GHX_BIN="$TEST_TMPDIR/named2" PATH="$TEST_TMPDIR/recording:$PATH" "$BASH" "$PROBE" "$SEAM" call api user >/dev/null 2>&1
assert_eq "default-routes-reads: gh-reads runs the CLI GHX_BIN names" "named api -i user" "$(cat "$TEST_TMPDIR/calls")"
cp "$TEST_TMPDIR/named2" "$TEST_TMPDIR/named3"
: >"$TEST_TMPDIR/calls"
(cd "$TEST_TMPDIR" && env -u RUNNER_TEMP GHX_BIN=./named3 PATH="$TEST_TMPDIR/recording:$PATH" "$BASH" "$PROBE" "$SEAM" call-from "$EMPTY_PATH" api user >/dev/null 2>&1)
assert_eq "default-routes-reads: a relative GHX_BIN reaches gh-reads after the script changes directory" "named api -i user" "$(cat "$TEST_TMPDIR/calls")"

out=$(env -u SOURCE_CONTROL_PR_EVENT_TYPES "$BASH" "$PROBE" "$SEAM" event-types)
assert_contains "unset SOURCE_CONTROL_PR_EVENT_TYPES: the default set holds the PR state-change type" \
  "$out" "com.github.pull_request.state.changed.v1"

out=$(SOURCE_CONTROL_PR_EVENT_TYPES=com.github.pull_request.review.submitted.v1 "$BASH" "$PROBE" "$SEAM" event-types)
assert_eq "SOURCE_CONTROL_PR_EVENT_TYPES: replaces the default set" "com.github.pull_request.review.submitted.v1" "$out"

[[ $FAIL -eq 0 ]] || exit 1
