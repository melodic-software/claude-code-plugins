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

printf '\n%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
[[ "$FAILED" -eq 0 ]]
