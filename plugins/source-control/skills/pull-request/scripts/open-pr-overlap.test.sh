#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/open-pr-overlap.sh"
FIXTURE="$SCRIPT_DIR/open-pr-overlap.fixture.json"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=plugins/source-control/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

STUB_DIR="$TEST_TMPDIR/stubs"
mkdir -p "$STUB_DIR"
cat >"$STUB_DIR/gh" <<'STUB_EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB_LOG"
case "${STUB_FAIL:-}" in
  '') ;;
  silent) exit 1 ;;
  notices) printf 'gh-reads: GitHub reads pause 60s for a rate limit (core pool, until epoch 1796262264 from fallback)\r\ngh-reads: GitHub rate limit cool-down for 600s more (until epoch 1796262804, cooldown-core); not called\r\n\r\n' >&2; exit 1 ;;
  *) printf 'gh-reads: GitHub rate limit cool-down for 600s more (until epoch 1796262804, cooldown-core); not called\r\n\r\nHTTP 502: Bad Gateway\r\n' >&2; exit 1 ;;
esac
[[ "$1 $2" == "pr list" && " $* " == *" --state open "* && " $* " == *" number,headRefName,headRepository,changedFiles,files "* ]] || exit 99
cat "$STUB_JSON"
STUB_EOF
chmod +x "$STUB_DIR/gh"
export PATH="$STUB_DIR:$PATH"
export STUB_LOG="$TEST_TMPDIR/gh.log" STUB_JSON="$TEST_TMPDIR/open.json"
respond() { jq "$1" "$FIXTURE" >"$STUB_JSON"; }

REPO="$TEST_TMPDIR/repo"
OWN_BRANCH=$(jq -r '.[0].headRefName' "$FIXTURE")
OWN_PATH=$(jq -r '.[0].files[1].path' "$FIXTURE")
THEIR_PATH=$(jq -r '.[1].files[1].path' "$FIXTURE")
git init -q -b main "$REPO"
git -C "$REPO" remote add origin "https://github.com/$(jq -r '.[0].headRepository.nameWithOwner' "$FIXTURE").git"
mkdir -p "$REPO/${OWN_PATH%/*}" "$REPO/${THEIR_PATH%/*}" "$REPO/docs"
echo a >"$REPO/$OWN_PATH"
printf 'unchanged\n%.0s' {1..20} >"$REPO/$THEIR_PATH"
git -C "$REPO" add .
git -C "$REPO" -c user.name=t -c user.email=t@t commit -q -m base
git -C "$REPO" switch -q -c "$OWN_BRANCH"
echo changed >"$REPO/$OWN_PATH"
git -C "$REPO" mv "$THEIR_PATH" "$REPO/docs/moved.test.sh"
echo new >"$REPO/docs/café.md"
git -C "$REPO" add .
git -C "$REPO" -c user.name=t -c user.email=t@t commit -q -m mine

respond '.'
out=$(bash "$SCRIPT" --dir "$REPO" --base main 2>"$TEST_TMPDIR/err")
assert_exit "an overlap exits 0" 0 "$?"
assert_eq "the other PR is listed by the old path of a file this branch renamed; the branch's own PR is not" \
  "$(printf '#20157\tacme/widgets:fix/findings-test-env-leak-path\t%s' "$THEIR_PATH")" "$out"
assert_eq "an overlap writes nothing to stderr" "" "$(cat "$TEST_TMPDIR/err")"
assert_not_contains "no PR title is printed" "$out" "$(jq -r '.[1].title' "$FIXTURE")"

respond '.[0].headRepository.nameWithOwner = "someone/widgets"'
out=$(bash "$SCRIPT" --dir "$REPO" --base main 2>/dev/null)
assert_contains "a fork's PR on the same branch name is listed" "$out" "#20158	someone/widgets:$OWN_BRANCH	$OWN_PATH"

respond '.[1].files[1].path = "docs/café.md"'
out=$(bash "$SCRIPT" --dir "$REPO" --base main 2>/dev/null)
assert_contains "a non-ASCII path this branch adds matches the forge's raw path" "$out" "docs/café.md"

: >"$STUB_LOG"
respond '.'
bash "$SCRIPT" --dir "$REPO" --base main --repo acme/widgets >/dev/null 2>&1
assert_eq "one list call" "1" "$(wc -l <"$STUB_LOG" | tr -d ' ')"
assert_contains "the list call carries --repo" "$(cat "$STUB_LOG")" "--repo acme/widgets"
assert_contains "the list call reads up to 1000 open PRs" "$(cat "$STUB_LOG")" "--limit 1000"

respond '[.[1] | .files[1].path = "elsewhere.md"]'
out=$(bash "$SCRIPT" --dir "$REPO" --base main 2>&1)
assert_exit "no overlap exits 0" 0 "$?"
assert_eq "no overlap prints nothing" "" "$out"

respond '[.[1] | .files[1].path = "elsewhere.md" | .changedFiles = 300]'
out=$(bash "$SCRIPT" --dir "$REPO" --base main 2>"$TEST_TMPDIR/err")
assert_eq "a PR with more files than the read returned lists nothing on stdout" "" "$out"
assert_contains "it is named on stderr as partial" "$(cat "$TEST_TMPDIR/err")" "partial: #20157 lists 2 of its 300 files"

respond '.[1] | .files = [] | [limit(1000; repeat(.))]'
out=$(bash "$SCRIPT" --dir "$REPO" --base main 2>"$TEST_TMPDIR/err")
assert_contains "a list as long as the limit is named partial" "$(cat "$TEST_TMPDIR/err")" "partial: only the newest 1000 open pull requests were read"

out=$(STUB_FAIL=1 bash "$SCRIPT" --dir "$REPO" --base main 2>"$TEST_TMPDIR/err")
assert_exit "a failed list read fails open" 0 "$?"
assert_eq "a failed list read lists nothing" "" "$out"
assert_eq "a failed list read names itself and gh's error, past gh-reads notices" "open-pr-overlap: skipped: the open pull request list could not be read: HTTP 502: Bad Gateway" "$(cat "$TEST_TMPDIR/err")"

STUB_FAIL=silent bash "$SCRIPT" --dir "$REPO" --base main >/dev/null 2>"$TEST_TMPDIR/err"
assert_eq "a silent failed read ends at the reason" "open-pr-overlap: skipped: the open pull request list could not be read" "$(cat "$TEST_TMPDIR/err")"

STUB_FAIL=notices bash "$SCRIPT" --dir "$REPO" --base main >/dev/null 2>"$TEST_TMPDIR/err"
assert_eq "a read that fails with gh-reads notices alone names the last one" "open-pr-overlap: skipped: the open pull request list could not be read: gh-reads: GitHub rate limit cool-down for 600s more (until epoch 1796262804, cooldown-core); not called" "$(cat "$TEST_TMPDIR/err")"

echo 'not json' >"$STUB_JSON"
out=$(bash "$SCRIPT" --dir "$REPO" --base main 2>"$TEST_TMPDIR/err")
assert_exit "an unparsable list fails open" 0 "$?"
assert_contains "an unparsable list names itself" "$(cat "$TEST_TMPDIR/err")" "skipped: the open pull request list did not parse: "
assert_contains "an unparsable list carries jq's error" "$(cat "$TEST_TMPDIR/err")" "parse error"
assert_eq "the reason is one line" "1" "$(wc -l <"$TEST_TMPDIR/err" | tr -d ' ')"

: >"$STUB_LOG"
out=$(bash "$SCRIPT" --dir "$REPO" --base no-such-ref 2>"$TEST_TMPDIR/err")
assert_exit "an unreadable base fails open" 0 "$?"
assert_contains "an unreadable base names the diff" "$(cat "$TEST_TMPDIR/err")" "git diff no-such-ref...HEAD failed"
assert_eq "an unreadable base makes no forge call" "" "$(cat "$STUB_LOG")"

bash "$SCRIPT" --dir "$REPO" --base "$OWN_BRANCH" >/dev/null 2>&1
assert_exit "a branch with no changes exits 0" 0 "$?"
assert_eq "a branch with no changes makes no forge call" "" "$(cat "$STUB_LOG")"

bash "$SCRIPT" --dir "$REPO" >/dev/null 2>&1
assert_exit "a missing --base is a usage error" 1 "$?"
bash "$SCRIPT" --dir "$TEST_TMPDIR/missing" --base main >/dev/null 2>&1
assert_exit "--dir naming no directory is a usage error" 1 "$?"
bash "$SCRIPT" --dir "$REPO" --base main --bogus >/dev/null 2>&1
assert_exit "an unknown argument is a usage error" 1 "$?"

[[ $FAILED -eq 0 ]] || exit 1
exit 0
