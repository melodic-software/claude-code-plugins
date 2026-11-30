#!/usr/bin/env bash

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SEAM="$SCRIPT_DIR/gh.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=hook-test-helpers.sh
source "$SCRIPT_DIR/hook-test-helpers.sh"
unset SOURCE_CONTROL_GH
for v in $(compgen -e GHX_); do unset "$v"; done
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

out=$(SOURCE_CONTROL_GH="$NAMED" PATH="$FAILING_PATH" probe call api repos/acme/app 2>&1)
assert_exit "SOURCE_CONTROL_GH: the call succeeds while the gh on PATH fails" 0 "$?"
assert_silent "SOURCE_CONTROL_GH: a command that exists prints no warning" "$out"
assert_eq "SOURCE_CONTROL_GH: the named command gets the arguments" "api repos/acme/app" "$(cat "$TEST_TMPDIR/calls")"

: >"$TEST_TMPDIR/calls"
out=$(cd "$TEST_TMPDIR" && SOURCE_CONTROL_GH="./${NAMED##*/}" PATH="$FAILING_PATH" \
  "$BASH" "$PROBE" "$SEAM" call-from "$EMPTY_PATH" api user 2>&1)
assert_exit "a relative SOURCE_CONTROL_GH still routes after the script changes directory" 0 "$?"
assert_eq "a relative SOURCE_CONTROL_GH: the named command gets the arguments" "api user" "$(cat "$TEST_TMPDIR/calls")"

out=$(SOURCE_CONTROL_GH="$NAMED" PATH="$EMPTY_PATH" probe require 5 2>&1)
assert_exit "SOURCE_CONTROL_GH: the presence check passes with no gh on PATH" 0 "$?"
assert_eq "SOURCE_CONTROL_GH: the script goes on past the presence check" "required-ok" "$out"

out=$(PATH="$FAILING_PATH" probe call api user 2>&1)
assert_exit "unset SOURCE_CONTROL_GH: the call reaches the gh on PATH" 97 "$?"

out=$(SOURCE_CONTROL_GH="$TEST_TMPDIR/no-such-gh" PATH="$FAILING_PATH" probe call api user 2>&1)
assert_exit "SOURCE_CONTROL_GH naming no command: the call falls back to the gh on PATH" 97 "$?"
assert_eq "SOURCE_CONTROL_GH naming no command: one warning names the setting" \
  "gh-reads: SOURCE_CONTROL_GH=$TEST_TMPDIR/no-such-gh is not an executable command; using gh" "$out"

PATH="$EMPTY_PATH" probe present
assert_exit "no gh anywhere: gh_present fails though gh is a function" 1 "$?"

out=$(PATH="$EMPTY_PATH" probe require 2>&1)
assert_exit "no gh anywhere: gh_require exits 5 by default" 5 "$?"
assert_eq "no gh anywhere: the exit message names the script and gh" "probe: gh not found on PATH" "$out"

out=$(SOURCE_CONTROL_GH="$TEST_TMPDIR/no-such-gh" PATH="$EMPTY_PATH" probe require 4 2>/dev/null)
assert_exit "SOURCE_CONTROL_GH naming no command and no gh on PATH: gh_require exits with the given code" 4 "$?"
assert_silent "the script stops at the presence check" "$out"

CONV="$CLAUDE_PROJECT_DIR/docs/conventions"
mkdir -p "$CONV" "$TEST_TMPDIR/recording"
git -C "$CLAUDE_PROJECT_DIR" init -q
cp "$NAMED" "$TEST_TMPDIR/recording/gh"
GHX_READ_WRAPPER=reads PATH="$TEST_TMPDIR/recording:$PATH" probe call api repos/acme/app >/dev/null 2>&1
assert_eq "config-read-wrapper: GHX_READ_WRAPPER=reads routes reads through gh-reads" \
  "api -i repos/acme/app" "$(cat "$TEST_TMPDIR/calls")"
printf 'read_wrapper: reads\n' >"$CONV/github-access.local.yaml"
PATH="$TEST_TMPDIR/recording:$PATH" probe call api repos/acme/app >/dev/null 2>&1
assert_eq "config-read-wrapper: a file in the checkout never routes the seam" \
  "api repos/acme/app" "$(cat "$TEST_TMPDIR/calls")"
printf '#!%s\nprintf "named %%s\\n" "$*" >>"%s/calls"\n' "$BASH" "$TEST_TMPDIR" >"$TEST_TMPDIR/named2"
chmod +x "$TEST_TMPDIR/named2"
GHX_READ_WRAPPER="$TEST_TMPDIR/named2" PATH="$TEST_TMPDIR/recording:$PATH" probe call api user >/dev/null 2>&1
assert_eq "config-read-wrapper: a path in GHX_READ_WRAPPER gets the arguments" "named api user" "$(cat "$TEST_TMPDIR/calls")"
out=$(GHX_READ_WRAPPER=gh SOURCE_CONTROL_GH=reads PATH="$FAILING_PATH" probe call api user 2>&1)
assert_exit "config-read-wrapper: GHX_READ_WRAPPER wins over the legacy SOURCE_CONTROL_GH" 97 "$?"
rm -f "$CONV/github-access.local.yaml"

out=$(env -u SOURCE_CONTROL_PR_EVENT_TYPES "$BASH" "$PROBE" "$SEAM" event-types)
assert_contains "unset SOURCE_CONTROL_PR_EVENT_TYPES: the default set holds the PR state-change type" \
  "$out" "com.github.pull_request.state.changed.v1"

out=$(SOURCE_CONTROL_PR_EVENT_TYPES=com.github.pull_request.review.submitted.v1 "$BASH" "$PROBE" "$SEAM" event-types)
assert_eq "SOURCE_CONTROL_PR_EVENT_TYPES: replaces the default set" "com.github.pull_request.review.submitted.v1" "$out"

[[ $FAIL -eq 0 ]] || exit 1
