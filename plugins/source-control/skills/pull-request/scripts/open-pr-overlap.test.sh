#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/open-pr-overlap.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=../../../scripts/test-helpers.sh
source "$SCRIPT_DIR/../../../scripts/test-helpers.sh"

STUB_DIR="$TEST_TMPDIR/stubs"
mkdir -p "$STUB_DIR"
cat >"$STUB_DIR/gh" <<'STUB_EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$STUB_LOG"
[[ -z "${STUB_FAIL:-}" ]] || exit 1
[[ "$1 $2" == "pr list" && " $* " == *" --state open "* && " $* " == *" number,title,headRefName,files "* ]] || exit 99
cat "$STUB_JSON"
STUB_EOF
chmod +x "$STUB_DIR/gh"
export PATH="$STUB_DIR:$PATH"
export STUB_LOG="$TEST_TMPDIR/gh.log" STUB_JSON="$TEST_TMPDIR/open.json"

REPO="$TEST_TMPDIR/repo"
git init -q -b main "$REPO"
mkdir -p "$REPO/lib"
echo a >"$REPO/lib/adapters.sh"
echo b >"$REPO/README.md"
git -C "$REPO" add .
git -C "$REPO" -c user.name=t -c user.email=t@t commit -q -m base
git -C "$REPO" switch -q -c fix/mine
echo changed >"$REPO/lib/adapters.sh"
echo new >"$REPO/lib/new.sh"
git -C "$REPO" add .
git -C "$REPO" -c user.name=t -c user.email=t@t commit -q -m mine

cat >"$STUB_JSON" <<'EOF'
[
  {"number": 30, "title": "fix: mine, already open", "headRefName": "fix/mine", "files": [{"path": "lib/adapters.sh"}]},
  {"number": 29, "title": "feat: same hunk", "headRefName": "fix/theirs", "files": [{"path": "lib/adapters.sh"}, {"path": "README.md"}, {"path": "lib/new.sh"}]},
  {"number": 28, "title": "docs: readme only", "headRefName": "docs/readme", "files": [{"path": "README.md"}]},
  {"number": 27, "title": "chore: no files read", "headRefName": "chore/x", "files": []}
]
EOF

out=$(bash "$SCRIPT" --dir "$REPO" --base main 2>"$TEST_TMPDIR/err")
assert_exit "an overlap exits 0" 0 "$?"
assert_eq "only the other branch sharing a changed file is listed, with the shared paths" \
  "$(printf '#29\tfix/theirs\tfeat: same hunk\tlib/adapters.sh lib/new.sh')" "$out"
assert_eq "an overlap writes nothing to stderr" "" "$(cat "$TEST_TMPDIR/err")"

out=$(bash "$SCRIPT" --dir "$REPO" --base main --branch other 2>/dev/null)
assert_contains "--branch names the head left out, so the current branch's own PR is listed" "$out" "#30"

: >"$STUB_LOG"
bash "$SCRIPT" --dir "$REPO" --base main --repo acme/widgets >/dev/null 2>&1
assert_eq "one list call, naming --repo" "1" "$(wc -l <"$STUB_LOG" | tr -d ' ')"
assert_contains "the list call carries --repo" "$(cat "$STUB_LOG")" "--repo acme/widgets"

echo '[{"number": 28, "title": "docs", "headRefName": "docs/readme", "files": [{"path": "README.md"}]}]' >"$STUB_JSON"
out=$(bash "$SCRIPT" --dir "$REPO" --base main 2>&1)
assert_exit "no overlap exits 0" 0 "$?"
assert_eq "no overlap prints nothing" "" "$out"

out=$(STUB_FAIL=1 bash "$SCRIPT" --dir "$REPO" --base main 2>"$TEST_TMPDIR/err")
assert_exit "a failed list read fails open" 0 "$?"
assert_eq "a failed list read lists nothing" "" "$out"
assert_contains "a failed list read names itself" "$(cat "$TEST_TMPDIR/err")" "skipped: the open pull request list could not be read"

echo 'not json' >"$STUB_JSON"
out=$(bash "$SCRIPT" --dir "$REPO" --base main 2>"$TEST_TMPDIR/err")
assert_exit "an unparsable list fails open" 0 "$?"
assert_contains "an unparsable list names itself" "$(cat "$TEST_TMPDIR/err")" "did not parse"

: >"$STUB_LOG"
out=$(bash "$SCRIPT" --dir "$REPO" --base no-such-ref 2>"$TEST_TMPDIR/err")
assert_exit "an unreadable base fails open" 0 "$?"
assert_contains "an unreadable base names the diff" "$(cat "$TEST_TMPDIR/err")" "git diff no-such-ref...HEAD failed"
assert_eq "an unreadable base makes no forge call" "" "$(cat "$STUB_LOG")"

bash "$SCRIPT" --dir "$REPO" --base fix/mine >/dev/null 2>&1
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
