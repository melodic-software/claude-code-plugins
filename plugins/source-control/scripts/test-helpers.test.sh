#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

caller="$(mkrepo)" || exit 2
git -C "$caller" config user.email caller@example.com
git -C "$caller" config user.name caller
git -C "$caller" config commit.gpgsign true
caller_state() {
  cksum <"$caller/.git/config"
  git -C "$caller" rev-parse HEAD
}
before="$(caller_state)"
mkdir -p "$TEST_TMPDIR/bin" "$TEST_TMPDIR/suite"
printf '#!/usr/bin/env bash\nexit 1\n' >"$TEST_TMPDIR/bin/mktemp"
chmod +x "$TEST_TMPDIR/bin/mktemp"

in_caller() {
  OUT="$(cd "$caller" && HELPERS="$SCRIPT_DIR/test-helpers.sh" bash -c "source \"\$HELPERS\"
TEST_TMPDIR='$TEST_TMPDIR/suite'
$1
echo went-on" 2>&1)"
  RC=$?
}

assert_refused() {
  assert_exit "$1: the suite stops" 2 "$RC"
  assert_not_contains "$1: nothing runs after it" "$OUT" "went-on"
  assert_eq "$1: the caller's git config and commit are unchanged" "$before" "$(caller_state)"
}

in_caller "PATH='$TEST_TMPDIR/bin':\$PATH; repo=\"\$(mkrepo)\" || exit 2"
assert_refused "mkrepo with a failing mktemp"
in_caller "PATH='$TEST_TMPDIR/bin':\$PATH; dir=\"\$(native_mktemp_dir)\" || exit 2"
assert_refused "native_mktemp_dir with a failing mktemp"

for row in "|an empty path" "$TEST_TMPDIR/absent|not a folder" "$caller|outside the suite's temporary folder"; do
  in_caller "set_fixture_identity '${row%%|*}'"
  assert_refused "${row#*|}"
  assert_contains "${row#*|}: the reason is named" "$OUT" "it is ${row#*|}"
  assert_contains "${row#*|}: the fix is named" "$OUT" "Fix: create the repository with mktemp -d under"
done

in_caller "TEST_TMPDIR='$TEST_TMPDIR/absent'; set_fixture_identity '$caller'"
assert_refused "a temporary folder that does not exist"

in_caller "repo=\"\$(mkrepo)\" || exit 2; git -C \"\$repo\" config --local user.email"
assert_exit "a fixture in the temporary folder is accepted" 0 "$RC"
assert_contains "the fixture carries the test identity" "$OUT" "t@t.t"

shared="$TEST_TMPDIR/shared"
mkdir -p "$shared/api-budget"
printf 'core 4102444800\n' >"$shared/api-budget/stop"
in_suite() {
  OUT="$(env -u RUNNER_TEMP TMPDIR="$shared" HELPERS="$SCRIPT_DIR/test-helpers.sh" "$@" 2>&1)"
  RC=$?
}
left_behind() { find "$shared" -mindepth 1 -maxdepth 1 ! -name api-budget; }

assert_private_folder() {
  local suite="$TEST_TMPDIR/suite/shape.sh"
  {
    cat
    cat <<'REPORT'
[[ -d "$RUNNER_TEMP" && ! -e "$RUNNER_TEMP/api-budget/stop" ]] && echo private
exit 7
REPORT
  } >"$suite"
  in_suite bash "$suite"
  assert_eq "$1: the suite's folder has no other process's stop file" private "$OUT"
  assert_exit "$1: the suite keeps its exit status" 7 "$RC"
  assert_eq "$1: nothing is left in the shared folder" "" "$(left_behind)"
}

assert_private_folder "no trap" <<'SUITE'
source "$HELPERS"
SUITE
assert_private_folder "a trap set before the helpers" <<'SUITE'
own="$(mktemp -d)" || exit 2
trap 'rm -rf "$own"' EXIT
source "$HELPERS"
SUITE
assert_private_folder "a trap set after the helpers" <<'SUITE'
source "$HELPERS"
own="$(mktemp -d)" || exit 2
trap 'rm -rf "$own"' EXIT
SUITE
assert_private_folder "a trap set and cleared" <<'SUITE'
source "$HELPERS"
trap 'echo cleared traps do not run' EXIT
trap - EXIT
SUITE
assert_private_folder "a trap in a subshell" <<'SUITE'
source "$HELPERS"
(trap : EXIT)
SUITE
assert_private_folder "an exit trap set again from trap -p" <<'SUITE'
source "$HELPERS"
eval "$(trap -p EXIT)"
SUITE
assert_private_folder "a trap that saves the exit status and exits with it" <<'SUITE'
source "$HELPERS"
trap 'status=$?; exit "$status"' EXIT
SUITE
assert_private_folder "a trap that saves the exit status, set before the helpers" <<'SUITE'
trap 'status=$?; exit "$status"' EXIT
source "$HELPERS"
SUITE
assert_private_folder "a trap that saves the exit status under errexit" <<'SUITE'
set -euo pipefail
source "$HELPERS"
trap 'status=$?; exit "$status"' EXIT
SUITE
assert_private_folder "an exit trap named by number" <<'SUITE'
source "$HELPERS"
trap 'exit "$?"' 0
SUITE
assert_private_folder "a trap reset without an action" <<'SUITE'
source "$HELPERS"
trap 'echo reset traps do not run' EXIT
trap EXIT
SUITE
assert_private_folder "traps listed under nounset" <<'SUITE'
set -u
source "$HELPERS"
trap >/dev/null
SUITE

cat >"$TEST_TMPDIR/suite/signals.sh" <<'SUITE'
source "$HELPERS"
read -ra signals <<<"$SIGNALS"
trap 'echo cleanup' "${signals[@]}"
kill -TERM "$$"
exit 7
SUITE
for signals in "INT TERM EXIT" "EXIT INT TERM"; do
  in_suite SIGNALS="$signals" bash "$TEST_TMPDIR/suite/signals.sh"
  assert_eq "trap $signals: the action runs for the signal and at exit" $'cleanup\ncleanup' "$OUT"
  assert_exit "trap $signals: the suite keeps its exit status" 7 "$RC"
  assert_eq "trap $signals: nothing is left in the shared folder" "" "$(left_behind)"
done

cat >"$TEST_TMPDIR/suite/names-folder.sh" <<'SUITE'
[[ -z "${FIRST_ON_PATH:-}" ]] || PATH="$FIRST_ON_PATH:$PATH"
source "$HELPERS"
echo "folder: $RUNNER_TEMP"
SUITE
in_suite RUNNER_TEMP="$shared" bash "$TEST_TMPDIR/suite/names-folder.sh"
assert_eq "a RUNNER_TEMP that the caller sets is kept" "folder: $shared" "$OUT"
assert_file_exists "a RUNNER_TEMP that the caller sets is not removed" "$shared/api-budget/stop"

in_suite FIRST_ON_PATH="$TEST_TMPDIR/bin" bash "$TEST_TMPDIR/suite/names-folder.sh"
assert_exit "no private folder: the suite stops" 2 "$RC"
assert_not_contains "no private folder: nothing runs after it" "$OUT" "folder:"

printf '\n%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
[[ "$FAILED" -eq 0 ]]
