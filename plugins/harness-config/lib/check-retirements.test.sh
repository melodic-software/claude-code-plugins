#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/check-retirements.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

assert_eq() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "expected [$2], got [$3]"; fi
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "expected to contain: $3 -- got: $2" ;;
  esac
}
assert_file_eq() {
  if cmp -s "$2" "$3"; then pass "$1"; else fail "$1" "files differ: $(od -c "$3" | head -5)"; fi
}

mkrepo() {
  local d="$TEST_TMPDIR/$1"
  mkdir -p "$d"
  if command -v git >/dev/null 2>&1; then
    git -C "$d" init -q 2>/dev/null
  else
    mkdir -p "$d/.git"
  fi
  printf '%s' "$d"
}

manifest() { cat >"$1"; }

OUT=""
ERR=""
RC=0
run() {
  OUT="$(bash "$SCRIPT" "$@" 2>"$TEST_TMPDIR/err")"
  RC=$?
  ERR="$(cat "$TEST_TMPDIR/err")"
}

good_record() {
  printf 'id: %s\nretired: 2026-09-01\nplugin_version: 1.2.3\nkind: %s\npath: %s\naction: %s\nnote: fixture record\n' "$1" "$2" "$3" "$4"
  shift 4
  local extra
  for extra in "$@"; do printf '%s\n' "$extra"; done
}

run --help
assert_exit "case 1: --help exits 0" 0 "$RC"
assert_contains "case 1: --help prints usage" "$OUT" "Usage:"
run -h
assert_exit "case 1: -h exits 0" 0 "$RC"

r="$(mkrepo usage)"
m="$TEST_TMPDIR/usage.yaml"
good_record fx-r001 file .claude/old.json delete | manifest "$m"
run
assert_exit "case 2: no --manifest exits 2" 2 "$RC"
run --manifest "$TEST_TMPDIR/does-not-exist.yaml" --root "$r"
assert_exit "case 2: missing manifest exits 2" 2 "$RC"
run --manifest "$m" --root "$TEST_TMPDIR/no-such-root"
assert_exit "case 2: missing --root exits 2" 2 "$RC"
run --manifest "$m" --root "$r" --nope
assert_exit "case 2: unknown argument exits 2" 2 "$RC"
run --manifest "$m" --root "$r" --i-migrated
assert_exit "case 2: --i-migrated without --clean exits 2" 2 "$RC"
run --manifest "$m" --root "$r" --clean
assert_exit "case 2: --clean with no id exits 2" 2 "$RC"
run --manifest
assert_exit "case 2: --manifest with no value exits 2" 2 "$RC"

r="$(mkrepo file-kind)"
mkdir -p "$r/.claude"
printf '{}\n' >"$r/.claude/old.json"
m="$TEST_TMPDIR/file.yaml"
good_record fx-r001 file .claude/old.json delete | manifest "$m"
run --manifest "$m" --root "$r"
assert_exit "case 3: present file is an active leftover (exit 1)" 1 "$RC"
assert_eq "case 3: one TSV row" "1" "$(printf '%s\n' "$OUT" | grep -c .)"
assert_eq "case 3: TSV row has 6 columns" "6" "$(printf '%s\n' "$OUT" | awk -F '\t' '{ print NF }')"
assert_eq "case 3: TSV row content" "$(printf 'fx-r001\tfile\t.claude/old.json\tdelete\tactive\tfixture record')" "$OUT"
assert_contains "case 3: stderr summary counts the active hit" "$ERR" "1 active leftover(s)"
rm "$r/.claude/old.json"
run --manifest "$m" --root "$r"
assert_exit "case 3: absent file exits 0" 0 "$RC"
assert_eq "case 3: absent file prints no row" "" "$OUT"
mkdir -p "$r/.claude/old.json"
run --manifest "$m" --root "$r"
assert_exit "case 3: a directory at a file record's path is not a hit" 0 "$RC"

r="$(mkrepo dir-kind)"
mkdir -p "$r/.claude/scratch"
m="$TEST_TMPDIR/dir.yaml"
good_record fx-r001 dir .claude/scratch delete | manifest "$m"
run --manifest "$m" --root "$r"
assert_exit "case 4: present dir exits 1" 1 "$RC"
assert_contains "case 4: dir row names the kind" "$OUT" "$(printf '\tdir\t')"
rmdir "$r/.claude/scratch"
run --manifest "$m" --root "$r"
assert_exit "case 4: absent dir exits 0" 0 "$RC"
printf 'x' >"$r/.claude/scratch"
run --manifest "$m" --root "$r"
assert_exit "case 4: a file at a dir record's path is not a hit" 0 "$RC"

r="$(mkrepo line-kind)"
printf 'node_modules/\n.claude/scratch/\ndist/\n' >"$r/.gitignore"
m="$TEST_TMPDIR/line.yaml"
good_record fx-r001 line .gitignore remove-line 'match: "^\.claude/scratch/$"' | manifest "$m"
run --manifest "$m" --root "$r"
assert_exit "case 5: matching line exits 1" 1 "$RC"
assert_contains "case 5: line row names remove-line" "$OUT" "$(printf '\tremove-line\t')"
printf 'node_modules/\ndist/\n' >"$r/.gitignore"
run --manifest "$m" --root "$r"
assert_exit "case 5: no matching line exits 0" 0 "$RC"
rm "$r/.gitignore"
run --manifest "$m" --root "$r"
assert_exit "case 5: missing file for a line record exits 0" 0 "$RC"

r="$(mkrepo reused-path)"
printf 'version: 2\nkey: new\n' >"$r/config.yaml"
m="$TEST_TMPDIR/content.yaml"
good_record fx-r001 file config.yaml migrate 'content_match: "^version: 1$"' 'successor: move keys into settings.yaml' | manifest "$m"
run --manifest "$m" --root "$r"
assert_exit "case 6: reused path with successor content is not a hit" 0 "$RC"
printf 'version: 1\nkey: old\n' >"$r/config.yaml"
run --manifest "$m" --root "$r"
assert_exit "case 6: old content at the same path is a hit" 1 "$RC"

r="$(mkrepo crlf)"
printf 'node_modules/\r\n.claude/scratch/\r\ndist/\r\n' >"$r/.gitignore"
m="$TEST_TMPDIR/crlf-line.yaml"
good_record fx-r001 line .gitignore remove-line 'match: "^\.claude/scratch/$"' | manifest "$m"
run --manifest "$m" --root "$r"
assert_exit "case 7: CRLF line matches a \$-anchored ERE" 1 "$RC"
printf 'version: 1\r\nkey: old\r\n' >"$r/config.yaml"
m="$TEST_TMPDIR/crlf-file.yaml"
good_record fx-r001 file config.yaml delete 'content_match: "^version: 1$"' | manifest "$m"
run --manifest "$m" --root "$r"
assert_exit "case 7: CRLF content_match matches a \$-anchored ERE" 1 "$RC"

r="$(mkrepo report-only)"
printf 'x\n' >"$r/old.txt"
printf 'y\n' >"$r/older.txt"
m="$TEST_TMPDIR/report-only.yaml"
good_record fx-r001 file old.txt delete 'status: report-only' | manifest "$m"
run --manifest "$m" --root "$r"
assert_exit "case 8: a report-only leftover exits 0" 0 "$RC"
assert_contains "case 8: the report-only row is still listed" "$OUT" "$(printf 'fx-r001\tfile\told.txt\tdelete\treport-only\t')"
{
  good_record fx-r001 file old.txt delete 'status: report-only'
  echo '---'
  good_record fx-r002 file older.txt delete 'status: active'
} | manifest "$m"
run --manifest "$m" --root "$r"
assert_exit "case 8: one active among report-only exits 1" 1 "$RC"
assert_eq "case 8: both rows listed" "2" "$(printf '%s\n' "$OUT" | grep -c .)"
assert_contains "case 8: summary splits active from report-only" "$ERR" "1 active leftover(s), 1 report-only"

r="$(mkrepo malformed)"
printf 'x\n' >"$r/present.txt"
m="$TEST_TMPDIR/bad.yaml"

bad_case() {
  local label="$1" field="$2" id="$3"
  run --manifest "$m" --root "$r"
  assert_exit "case 9: $label exits 2" 2 "$RC"
  assert_contains "case 9: $label names the field" "$ERR" "field '$field'"
  if [[ -n "$id" ]]; then
    assert_contains "case 9: $label names the record" "$ERR" "id: $id"
  fi
}

backslash=$(printf '%b' '\134')
tilde=$(printf '%b' '\176')

good_record fx-r001 symlink present.txt delete >"$m"
bad_case "bad kind" kind fx-r001
good_record fx-r001 line present.txt remove-line >"$m"
bad_case "line without match" match fx-r001
good_record fx-r001 file present.txt delete 'match: x' >"$m"
bad_case "match on kind file" match fx-r001
good_record fx-r001 dir present.txt delete 'content_match: x' >"$m"
bad_case "content_match on kind dir" content_match fx-r001
good_record fx-r001 file present.txt delete 'heading: "## leftover"' >"$m"
bad_case "heading on kind file" heading fx-r001
good_record fx-r001 line present.txt remove-line 'match: "^X$"' 'heading: convention_source' >"$m"
bad_case "heading that is not ATX" heading fx-r001
good_record fx-r001 file /etc/passwd delete >"$m"
bad_case "absolute path" path fx-r001
good_record fx-r001 file ../outside.txt delete >"$m"
bad_case "leading .. path" path fx-r001
good_record fx-r001 file a/../../b delete >"$m"
bad_case "embedded .. path" path fx-r001
good_record fx-r001 file "${tilde}/x" delete >"$m"
bad_case "tilde path" path fx-r001
good_record fx-r001 file "a${backslash}b" delete >"$m"
bad_case "backslash path" path fx-r001
good_record fx-r001 file 'C:/x' delete >"$m"
bad_case "drive path" path fx-r001
good_record fx-r001 dir . delete >"$m"
bad_case "dot path" path fx-r001
good_record fx-r001 dir ./ delete >"$m"
bad_case "dot-slash path" path fx-r001
good_record fx-r001 dir sub/. delete >"$m"
bad_case "trailing dot segment" path fx-r001
{
  good_record fx-r001 file present.txt delete
  echo '---'
  good_record fx-r001 file other.txt delete
} >"$m"
bad_case "duplicate id" id fx-r001
good_record fx-r001 file present.txt migrate >"$m"
bad_case "migrate without successor" successor fx-r001
good_record fx-r001 file present.txt remove-line >"$m"
bad_case "remove-line on kind file" action fx-r001
good_record fx-r001 line present.txt delete 'match: x' >"$m"
bad_case "delete on kind line" action fx-r001
good_record fx-r001 block present.txt migrate 'successor: s' >"$m"
bad_case "block without match" match fx-r001
good_record fx-r001 block present.txt delete 'match: x' >"$m"
bad_case "delete on kind block" action fx-r001
good_record fx-r001 block present.txt remove-line 'match: x' >"$m"
bad_case "remove-line on kind block" action fx-r001
good_record fx-r001 block present.txt migrate 'match: x' 'successor: s' 'heading: "## h"' >"$m"
bad_case "heading on kind block" heading fx-r001
good_record fx-r001 file present.txt delete 'status: retired' >"$m"
bad_case "bad status" status fx-r001
good_record fx-r001 file present.txt shred >"$m"
bad_case "bad action" action fx-r001
printf 'id: fx-r001\nretired: 2026-09-01\nplugin_version: 1.2.3\nkind: file\npath: present.txt\naction: delete\n' >"$m"
bad_case "missing note" note fx-r001
good_record fx-r001 file present.txt delete 'color: blue' >"$m"
bad_case "unknown key" color fx-r001
good_record fx-r001 line present.txt remove-line 'match: "("' >"$m"
bad_case "invalid ERE" match fx-r001
printf 'id: fx-r001\nretired: yesterday\nplugin_version: 1.2.3\nkind: file\npath: present.txt\naction: delete\nnote: n\n' >"$m"
bad_case "bad date" retired fx-r001
printf 'id: fx-r001\nretired: 2026-09-01\nplugin_version: v1\nkind: file\npath: present.txt\naction: delete\nnote: n\n' >"$m"
bad_case "bad semver" plugin_version fx-r001
good_record 'Fixture 1' file present.txt delete >"$m"
bad_case "bad id shape" id ""
printf 'retired: 2026-09-01\nplugin_version: 1.2.3\nkind: file\npath: present.txt\naction: delete\nnote: n\n' >"$m"
bad_case "missing id" id ""
{
  good_record fx-r001 file present.txt delete
  printf 'note: twice\n'
} >"$m"
bad_case "field set twice" note fx-r001

printf 'id: fx-r001\n  nested:\n    key: value\n' | manifest "$m"
run --manifest "$m" --root "$r"
assert_exit "case 9: nesting exits 2" 2 "$RC"
assert_contains "case 9: nesting names the line" "$ERR" "is not 'key: value'"

{
  good_record fx-r001 file present.txt delete
  echo '---'
  good_record fx-r002 teapot present.txt delete
} | manifest "$m"
run --manifest "$m" --root "$r"
assert_exit "case 9: a bad record fails the whole run" 2 "$RC"
assert_eq "case 9: no row is emitted for the valid record" "" "$OUT"
assert_contains "case 9: the bad record is named" "$ERR" "id: fx-r002"

r="$(mkrepo parsing)"
mkdir -p "$r/old dir"
printf 'x\n' >"$r/old dir/file.txt"
printf 'x\n' >"$r/plain.txt"
m="$TEST_TMPDIR/parsing.yaml"
{
  printf -- '# leading comment\r\n'
  printf -- '---\r\n'
  printf 'id: "fx-r001"\r\n'
  printf "retired: '2026-09-01'\r\n"
  printf 'plugin_version: 1.2.3\r\n'
  printf 'kind: file\r\n'
  printf "path: 'old dir/file.txt'\r\n"
  printf 'action: delete\r\n'
  printf '\r\n'
  printf 'note: "a note: with a colon, and # a hash"\r\n'
  printf -- '---\r\n'
  printf -- '# comment between records\r\n'
  printf 'id: fx-r002\r\n'
  printf 'retired: 2026-09-01\r\n'
  printf 'plugin_version: 1.2.3\r\n'
  printf 'kind: file\r\n'
  printf 'path: plain.txt\r\n'
  printf 'action: delete\r\n'
  printf 'note: plain\r\n'
  printf -- '---\r\n'
} >"$m"
run --manifest "$m" --root "$r"
assert_exit "case 10: CRLF manifest parses and detects" 1 "$RC"
assert_eq "case 10: both records evaluated" "2" "$(printf '%s\n' "$OUT" | grep -c .)"
assert_contains "case 10: quoted path with a space survives" "$OUT" "$(printf '\told dir/file.txt\t')"
assert_contains "case 10: quoted note keeps its colon and hash" "$OUT" "a note: with a colon, and # a hash"
assert_not_contains "case 10: quotes are stripped" "$OUT" '"fx-r001"'
assert_contains "case 10: summary counts records" "$ERR" "2 record(s)"

printf '# only a comment\n\n' >"$m"
run --manifest "$m" --root "$r"
assert_exit "case 10: an empty manifest is valid" 0 "$RC"
assert_contains "case 10: empty manifest reports zero records" "$ERR" "0 record(s)"

mkrepo relpath >/dev/null
mkdir -p "$TEST_TMPDIR/relpath/.claude"
printf '{}\n' >"$TEST_TMPDIR/relpath/.claude/old.json"
run --manifest "$TEST_TMPDIR/file.yaml" --root "$TEST_TMPDIR/relpath/"
assert_exit "case 11: trailing slash on --root is fine" 1 "$RC"
row_path="$(printf '%s\n' "$OUT" | cut -f3)"
assert_eq "case 11: path column is the declared repo-relative path" ".claude/old.json" "$row_path"
assert_not_contains "case 11: stdout never carries the root" "$OUT" "$TEST_TMPDIR"

r="$(mkrepo clean-file)"
mkdir -p "$r/.claude"
printf '{}\n' >"$r/.claude/old.json"
printf 'keep\n' >"$r/.claude/keep.json"
m="$TEST_TMPDIR/file.yaml"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 12: clean delete exits 0" 0 "$RC"
if [[ -e "$r/.claude/old.json" ]]; then fail "case 12: file removed" "still present"; else pass "case 12: file removed"; fi
if [[ -f "$r/.claude/keep.json" ]]; then pass "case 12: sibling untouched"; else fail "case 12: sibling untouched" "gone"; fi
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 12: clean with nothing present exits 1" 1 "$RC"
assert_contains "case 12: nothing-present is explained" "$ERR" "nothing present"
run --manifest "$m" --root "$r" --clean fx-r999
assert_exit "case 12: clean of an unknown id exits 2" 2 "$RC"
assert_contains "case 12: unknown id is named" "$ERR" "fx-r999"

r="$(mkrepo clean-symlink-parent)"
outside="$TEST_TMPDIR/outside-clean-symlink"
mkdir -p "$outside"
printf 'secret\n' >"$outside/old.json"
ln -s "$outside" "$r/.claude"
m="$TEST_TMPDIR/symlink-parent.yaml"
good_record fx-r001 file .claude/old.json delete | manifest "$m"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 12b: clean through a symlink parent exits 2" 2 "$RC"
assert_contains "case 12b: the refusal names the outside resolve" "$ERR" "resolves outside the repository root"
if [[ -f "$outside/old.json" ]]; then
  pass "case 12b: the external file is left untouched"
else
  fail "case 12b: the external file is left untouched" "deleted"
fi

r="$(mkrepo clean-guard)"
printf 'version: 2\n' >"$r/config.yaml"
m="$TEST_TMPDIR/clean-guard.yaml"
good_record fx-r001 file config.yaml delete 'content_match: "^version: 1$"' | manifest "$m"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 13: successor content at the path is not cleaned (exit 1)" 1 "$RC"
if [[ -f "$r/config.yaml" ]]; then pass "case 13: reused file preserved"; else fail "case 13: reused file preserved" "deleted"; fi
assert_contains "case 13: the reason is stated" "$ERR" "content no longer matches"

r="$(mkrepo clean-dir)"
mkdir -p "$r/.claude/scratch/deep"
printf 'x\n' >"$r/.claude/scratch/deep/f.txt"
printf 'keep\n' >"$r/.claude/keep.json"
m="$TEST_TMPDIR/dir.yaml"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 14: clean delete dir exits 0" 0 "$RC"
if [[ -e "$r/.claude/scratch" ]]; then fail "case 14: dir removed" "still present"; else pass "case 14: dir removed"; fi
if [[ -f "$r/.claude/keep.json" ]]; then pass "case 14: sibling untouched"; else fail "case 14: sibling untouched" "gone"; fi
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 14: dir clean with nothing present exits 1" 1 "$RC"

r="$(mkrepo clean-line)"
m="$TEST_TMPDIR/rm-line.yaml"
good_record fx-r001 line notes.txt remove-line 'match: "^X$"' | manifest "$m"

printf 'a\nX\nb\nX\nc\n' >"$r/notes.txt"
printf 'a\nb\nc\n' >"$TEST_TMPDIR/expected"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 15: remove-line exits 0" 0 "$RC"
assert_file_eq "case 15: LF file — unrelated lines byte-identical" "$TEST_TMPDIR/expected" "$r/notes.txt"
assert_contains "case 15: count reported" "$ERR" "removed 2 line(s)"

printf 'a\nX\nb' >"$r/notes.txt"
printf 'a\nb' >"$TEST_TMPDIR/expected"
run --manifest "$m" --root "$r" --clean fx-r001
assert_file_eq "case 15: missing final newline preserved" "$TEST_TMPDIR/expected" "$r/notes.txt"

printf 'a\nb\nX' >"$r/notes.txt"
printf 'a\nb\n' >"$TEST_TMPDIR/expected"
run --manifest "$m" --root "$r" --clean fx-r001
assert_file_eq "case 15: removing an unterminated last line keeps the newline of the line before it" "$TEST_TMPDIR/expected" "$r/notes.txt"

printf '  X\n\tindented\nX  \n' >"$r/notes.txt"
printf '  X\n\tindented\nX  \n' >"$TEST_TMPDIR/expected"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 15: no line matches exactly — nothing to clean (exit 1)" 1 "$RC"
assert_file_eq "case 15: whitespace-bearing lines untouched when nothing matches" "$TEST_TMPDIR/expected" "$r/notes.txt"

printf 'a\r\nX\r\nb\r\n' >"$r/notes.txt"
printf 'a\r\nb\r\n' >"$TEST_TMPDIR/expected"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 16: CRLF remove-line exits 0" 0 "$RC"
assert_file_eq "case 16: CRLF endings preserved on kept lines" "$TEST_TMPDIR/expected" "$r/notes.txt"

printf 'a\r\nX\nb\n' >"$r/notes.txt"
printf 'a\r\nb\n' >"$TEST_TMPDIR/expected"
run --manifest "$m" --root "$r" --clean fx-r001
assert_file_eq "case 16: mixed endings — each kept line keeps its own" "$TEST_TMPDIR/expected" "$r/notes.txt"

r="$(mkrepo clean-migrate)"
printf 'version: 1\n' >"$r/config.yaml"
m="$TEST_TMPDIR/migrate.yaml"
good_record fx-r001 file config.yaml migrate 'successor: move keys into settings.yaml under tools.legacy' | manifest "$m"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 17: migrate without --i-migrated exits 2" 2 "$RC"
assert_contains "case 17: refusal quotes the successor prose" "$ERR" "move keys into settings.yaml under tools.legacy"
assert_contains "case 17: refusal names the flag" "$ERR" "--i-migrated"
if [[ -f "$r/config.yaml" ]]; then pass "case 17: artifact preserved on refusal"; else fail "case 17: artifact preserved on refusal" "deleted"; fi
run --manifest "$m" --root "$r" --clean fx-r001 --i-migrated
assert_exit "case 17: migrate with --i-migrated exits 0" 0 "$RC"
if [[ -e "$r/config.yaml" ]]; then fail "case 17: artifact removed after migration" "still present"; else pass "case 17: artifact removed after migration"; fi

printf 'a\nold=1\nb\n' >"$r/.env"
printf 'a\nb\n' >"$TEST_TMPDIR/expected"
good_record fx-r002 line .env migrate 'match: "^old="' 'successor: set NEW in settings' | manifest "$m"
run --manifest "$m" --root "$r" --clean fx-r002
assert_exit "case 17: migrate line record refuses too" 2 "$RC"
run --manifest "$m" --root "$r" --clean fx-r002 --i-migrated
assert_exit "case 17: migrate line record cleans with --i-migrated" 0 "$RC"
assert_file_eq "case 17: migrate line record removes only the matched line" "$TEST_TMPDIR/expected" "$r/.env"

r="$(mkrepo clean-report-only)"
printf 'x\n' >"$r/old.txt"
m="$TEST_TMPDIR/clean-ro.yaml"
good_record fx-r001 file old.txt delete 'status: report-only' | manifest "$m"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 18: report-only record is cleanable on request" 0 "$RC"

r="$(mkrepo clean-bad-sibling)"
printf 'x\n' >"$r/old.txt"
m="$TEST_TMPDIR/clean-bad.yaml"
{
  good_record fx-r001 file old.txt delete
  echo '---'
  good_record fx-r002 nope old.txt delete
} | manifest "$m"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 19: clean fails on an invalid manifest" 2 "$RC"
if [[ -f "$r/old.txt" ]]; then pass "case 19: nothing cleaned from an invalid manifest"; else fail "case 19: nothing cleaned from an invalid manifest" "deleted"; fi

r="$(mkrepo default-root)"
mkdir -p "$r/.claude" "$r/sub/dir"
printf '{}\n' >"$r/.claude/old.json"
m="$TEST_TMPDIR/file.yaml"
OUT="$(cd "$TEST_TMPDIR" && CLAUDE_PROJECT_DIR="$r" bash "$SCRIPT" --manifest "$m" 2>/dev/null)"
RC=$?
assert_exit "case 20: CLAUDE_PROJECT_DIR supplies the root" 1 "$RC"
if command -v git >/dev/null 2>&1; then
  OUT="$(cd "$r/sub/dir" && env -u CLAUDE_PROJECT_DIR bash "$SCRIPT" --manifest "$m" 2>/dev/null)"
  RC=$?
  assert_exit "case 20: git toplevel supplies the root from a subdirectory" 1 "$RC"
  assert_eq "case 20: path stays repo-relative under the git rung" ".claude/old.json" "$(printf '%s\n' "$OUT" | cut -f3)"
else
  echo "SKIP: git not installed — git-toplevel rung not exercised" >&2
fi
OUT="$(cd "$TEST_TMPDIR" && CLAUDE_PROJECT_DIR="$r" bash "$SCRIPT" --manifest "$m" --root "$TEST_TMPDIR/parsing" 2>/dev/null)"
RC=$?
assert_exit "case 20: --root wins over CLAUDE_PROJECT_DIR" 0 "$RC"

r="$(mkrepo columns)"
mkdir -p "$r/d"
printf 'x\n' >"$r/f.txt"
printf 'X\n' >"$r/l.txt"
m="$TEST_TMPDIR/columns.yaml"
{
  good_record fx-r001 file f.txt delete
  echo '---'
  good_record fx-r002 dir d delete
  echo '---'
  good_record fx-r003 line l.txt remove-line 'match: "^X$"'
  echo '---'
  good_record fx-r004 file f.txt migrate 'successor: elsewhere' 'status: report-only'
} | manifest "$m"
run --manifest "$m" --root "$r"
assert_exit "case 21: mixed manifest exits 1" 1 "$RC"
assert_eq "case 21: four rows" "4" "$(printf '%s\n' "$OUT" | grep -c .)"
assert_eq "case 21: every row has 6 columns" "6" "$(printf '%s\n' "$OUT" | awk -F '\t' '{ print NF }' | sort -u | tr -d '\n')"
assert_eq "case 21: rows are in manifest order" "fx-r001 fx-r002 fx-r003 fx-r004" "$(printf '%s\n' "$OUT" | cut -f1 | tr '\n' ' ' | sed 's/ $//')"

r="$(mkrepo heading-scope)"
mkdir -p "$r/.claude"
m="$TEST_TMPDIR/heading.yaml"
good_record fx-r001 line .claude/doc.md remove-line \
  'match: "^docs/conventions/source-control/commit-convention\.yml$"' \
  'heading: "## convention_source"' | manifest "$m"

doc_fixture() {
  cat >"$1" <<'EOF'
# title

docs/conventions/source-control/commit-convention.yml

## other

docs/conventions/source-control/commit-convention.yml

## convention_source

docs/conventions/source-control/commit-convention.yml

### nested

docs/conventions/source-control/commit-convention.yml

## later

docs/conventions/source-control/commit-convention.yml
EOF
}

doc_fixture "$r/.claude/doc.md"
run --manifest "$m" --root "$r"
assert_exit "case 22: heading-scoped leftover exits 1" 1 "$RC"
assert_contains "case 22: heading-scoped leftover emits a row" "$OUT" "fx-r001"

cat >"$r/.claude/doc.md" <<'EOF'
# title

docs/conventions/source-control/commit-convention.yml

## other

docs/conventions/source-control/commit-convention.yml
EOF
run --manifest "$m" --root "$r"
assert_exit "case 22: decoy lines outside the heading are not a leftover" 0 "$RC"
assert_eq "case 22: decoy-only file prints no row" "" "$OUT"

cat >"$r/.claude/doc.md" <<'EOF'
## convention_source

something-else.yml
EOF
run --manifest "$m" --root "$r"
assert_exit "case 22: heading present without a matching body line is not a leftover" 0 "$RC"

doc_fixture "$r/.claude/doc.md"
printf '%s\n' \
  '# title' \
  '' \
  'docs/conventions/source-control/commit-convention.yml' \
  '' \
  '## other' \
  '' \
  'docs/conventions/source-control/commit-convention.yml' \
  '' \
  '## convention_source' \
  '' \
  '' \
  '### nested' \
  '' \
  '' \
  '## later' \
  '' \
  'docs/conventions/source-control/commit-convention.yml' \
  >"$TEST_TMPDIR/heading-expected"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 22: heading-scoped --clean exits 0" 0 "$RC"
assert_file_eq "case 22: --clean removes only in-section matches and keeps decoys" \
  "$TEST_TMPDIR/heading-expected" "$r/.claude/doc.md"
assert_contains "case 22: --clean reports two in-section lines" "$ERR" "removed 2 line(s)"

printf '## convention_source  \r\ndocs/conventions/source-control/commit-convention.yml\r\n## convention_source\r\ndocs/conventions/source-control/commit-convention.yml\r\n' \
  >"$r/.claude/doc.md"
run --manifest "$m" --root "$r"
assert_exit "case 22: trailing-space / CRLF heading still detects" 1 "$RC"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 22: CRLF heading-scoped --clean exits 0" 0 "$RC"
printf '## convention_source  \r\n## convention_source\r\n' >"$TEST_TMPDIR/heading-crlf-expected"
assert_file_eq "case 22: both heading-titled sections cleaned; heading lines kept" \
  "$TEST_TMPDIR/heading-crlf-expected" "$r/.claude/doc.md"

m="$TEST_TMPDIR/user-global.yaml"
{
  good_record fx-r001 file .claude/old.json delete
  echo '---'
  good_record fx-r002 dir .claude/scratch delete
} | manifest "$m"
fake_home="$(mkrepo fake-home)"
plain="$TEST_TMPDIR/not-a-repo"
for r in "$fake_home" "$plain"; do
  mkdir -p "$r/.claude/scratch"
  printf '{}\n' >"$r/.claude/old.json"
done
run_at() {
  local root="$1"
  shift
  OUT="$(HOME="$fake_home" GIT_CEILING_DIRECTORIES="$TEST_TMPDIR" bash "$SCRIPT" --manifest "$m" --root "$root" "$@" 2>"$TEST_TMPDIR/err")"
  RC=$?
  ERR="$(cat "$TEST_TMPDIR/err")"
}
for r in "$fake_home" "$plain"; do
  label="case 23 ($(basename "$r"))"
  run_at "$r"
  assert_exit "$label: the dir leftover still exits 1" 1 "$RC"
  assert_eq "$label: no file row, the dir row stays" "fx-r002" "$(printf '%s\n' "$OUT" | cut -f1 | tr '\n' ' ' | sed 's/ $//')"
  assert_contains "$label: the file record is reported skipped" "$ERR" "fx-r001: skipped: root is not a repository"
  run_at "$r" --clean fx-r001
  assert_exit "$label: --clean of the file record is refused (exit 2)" 2 "$RC"
  if [[ -f "$r/.claude/old.json" ]]; then pass "$label: the file is left in place"; else fail "$label: the file is left in place" "deleted"; fi
done
r="$(mkrepo in-repo)"
mkdir -p "$r/.claude"
printf '{}\n' >"$r/.claude/old.json"
run_at "$r"
assert_contains "case 23: a repository root outside HOME still reports the file row" "$OUT" "fx-r001"
r="$TEST_TMPDIR/bare-dot-git"
mkdir -p "$r/.git" "$r/.claude"
printf '{}\n' >"$r/.claude/old.json"
run_at "$r"
assert_contains "case 23: a .git that git rejects still reports the file row" "$OUT" "fx-r001"

r="$(mkrepo block-kind)"
m="$TEST_TMPDIR/block.yaml"
good_record fx-r001 block conf.yaml migrate "match: '^old[_]key:'" 'successor: move old_key to new.yaml' | manifest "$m"
printf 'registry_dir: tools/registry\n\nold_key:\n  budget: 5\n\n  nested:\n    - a\n\nverification:\n  command: make check\n' >"$r/conf.yaml"
run --manifest "$m" --root "$r"
assert_exit "case 24: block leftover exits 1" 1 "$RC"
assert_contains "case 24: block row names the kind" "$OUT" "$(printf '\tblock\t')"
run --manifest "$m" --root "$r" --clean fx-r001
assert_exit "case 24: block migrate without --i-migrated exits 2" 2 "$RC"
run --manifest "$m" --root "$r" --clean fx-r001 --i-migrated
assert_exit "case 24: block clean exits 0" 0 "$RC"
printf 'registry_dir: tools/registry\n\nverification:\n  command: make check\n' >"$TEST_TMPDIR/block-expected"
assert_file_eq "case 24: keys before and after the block survive byte for byte" "$TEST_TMPDIR/block-expected" "$r/conf.yaml"
assert_contains "case 24: count reported" "$ERR" "removed 6 line(s)"
run --manifest "$m" --root "$r"
assert_exit "case 24: re-run after clean is clean" 0 "$RC"

printf 'verification:\r\n  command: make check\r\nold_key:\r\n  budget: 5\r\n' >"$r/conf.yaml"
printf 'verification:\r\n  command: make check\r\n' >"$TEST_TMPDIR/block-expected"
run --manifest "$m" --root "$r" --clean fx-r001 --i-migrated
assert_file_eq "case 24: CRLF block at end of file" "$TEST_TMPDIR/block-expected" "$r/conf.yaml"

printf 'old_key:\n  budget: 5\nold_key_extra: kept\n' >"$r/conf.yaml"
printf 'old_key_extra: kept\n' >"$TEST_TMPDIR/block-expected"
run --manifest "$m" --root "$r" --clean fx-r001 --i-migrated
assert_file_eq "case 24: the next column-0 key ends the block" "$TEST_TMPDIR/block-expected" "$r/conf.yaml"

printf 'a: 1\nold_key:\n- x\n-\n  - y\nb: 2\n' >"$r/conf.yaml"
printf 'a: 1\nb: 2\n' >"$TEST_TMPDIR/block-expected"
run --manifest "$m" --root "$r" --clean fx-r001 --i-migrated
assert_file_eq "case 24: a sequence at the key's own indent belongs to the block" "$TEST_TMPDIR/block-expected" "$r/conf.yaml"

printf 'old_key:\n  budget: 5\n\n' >"$r/conf.yaml"
run --manifest "$m" --root "$r" --clean fx-r001 --i-migrated
assert_exit "case 24: a file holding only the block cleans" 0 "$RC"
if [[ -e "$r/conf.yaml" ]]; then fail "case 24: a file left empty is removed" "still present"; else pass "case 24: a file left empty is removed"; fi

r="$(mkrepo machine-scope)"
pdata="$TEST_TMPDIR/plugin-data"
mhome="$TEST_TMPDIR/machine-home"
mdrive="$TEST_TMPDIR/drive-d"
mkdir -p "$pdata/verdicts" "$pdata/attempts" "$pdata/runs" "$pdata/marks" "$pdata/hook-failure-audit" "$pdata/keep-me"
printf '#!/usr/bin/env bash\n' >"$pdata/hook-telemetry-sink.sh"
printf 'x\n' >"$pdata/verdicts/v.json"
mkdir -p "$mhome/.work/running-retros" "$mhome/claude-fleet/.work/running-retros" "$mhome/.work/keep" "$mdrive/.work"
printf 'x\n' >"$mhome/.work/running-retros/a.md"
printf 'x\n' >"$mdrive/.work/b.md"

T='~'
m="$TEST_TMPDIR/machine.yaml"
{
  good_record fx-r001 dir verdicts delete 'scope: plugin-data'
  echo '---'
  good_record fx-r002 file hook-telemetry-sink.sh delete 'scope: plugin-data'
  echo '---'
  good_record fx-r003 dir "${T}/.work/running-retros" delete 'scope: machine-ledger'
  echo '---'
  good_record fx-r004 dir "${T}/claude-fleet/.work/running-retros" delete 'scope: machine-ledger'
  echo '---'
  good_record fx-r005 dir 'D:\.work' delete 'scope: machine-ledger'
  echo '---'
  good_record fx-r006 dir marks delete 'scope: plugin-data' 'status: report-only'
} | manifest "$m"

run --manifest "$m" --root "$r" --plugin-data "$pdata" --home "$mhome" --drive-d "$mdrive"
assert_exit "case 25: report-first detect finds active machine-scope leftovers (exit 1)" 1 "$RC"
assert_eq "case 25: all 6 machine-scope rows reported" "6" "$(printf '%s\n' "$OUT" | grep -c .)"
if [[ -d "$pdata/verdicts" && -f "$pdata/hook-telemetry-sink.sh" && -d "$mhome/.work/running-retros" && -d "$mdrive/.work" ]]; then
  pass "case 25: report-first detect deletes nothing"
else
  fail "case 25: report-first detect deletes nothing" "something was deleted"
fi

run --manifest "$m" --root "$r" --plugin-data "$pdata" --home "$mhome" --drive-d "$mdrive" --clean fx-r001
assert_exit "case 26: machine-scope --clean without --apply is refused (exit 2)" 2 "$RC"
assert_contains "case 26: refusal names --apply" "$ERR" "--apply"
if [[ -d "$pdata/verdicts" ]]; then pass "case 26: refused clean leaves verdicts intact"; else fail "case 26: refused clean leaves verdicts intact" "deleted"; fi

run --manifest "$m" --root "$r" --plugin-data "$pdata" --home "$mhome" --drive-d "$mdrive" --clean fx-r001 --apply
assert_exit "case 26: machine-scope --clean --apply succeeds (exit 0)" 0 "$RC"
assert_contains "case 26: --clean --apply prints matching report row first" "$OUT" "fx-r001"
if [[ ! -e "$pdata/verdicts" && -d "$pdata/keep-me" && -f "$pdata/hook-telemetry-sink.sh" ]]; then
  pass "case 26: removed only verdicts and preserved siblings"
else
  fail "case 26: removed only verdicts and preserved siblings" "unexpected state"
fi

run --manifest "$m" --root "$r" --plugin-data "$pdata" --home "$mhome" --drive-d "$mdrive" --apply
assert_exit "case 27: batch --apply removes remaining active machine-scope delete records" 0 "$RC"
assert_contains "case 27: batch --apply reports matched records before removal" "$OUT" "fx-r002"
assert_contains "case 27: batch --apply reports legacy ledger record" "$OUT" "fx-r005"
if [[ ! -e "$pdata/hook-telemetry-sink.sh" && ! -e "$mhome/.work/running-retros" && ! -e "$mhome/claude-fleet/.work/running-retros" && ! -e "$mdrive/.work" && -d "$pdata/marks" && -d "$pdata/keep-me" && -d "$mhome/.work/keep" ]]; then
  pass "case 27: batch --apply removed active deletes only and kept report-only + non-matching dirs"
else
  fail "case 27: batch --apply removed active deletes only and kept report-only + non-matching dirs" "unexpected filesystem state"
fi

run --manifest "$m" --root "$r" --plugin-data "$pdata" --home "$mhome" --drive-d "$mdrive"
assert_exit "case 27: re-run detect after --apply exits 0 (only report-only marks left)" 0 "$RC"
assert_contains "case 27: report-only row still reported" "$OUT" "fx-r006"

bad_manifest_case() {
  local label="$1" scope="$2" kind="$3" path="$4"
  local bm="$TEST_TMPDIR/bad-machine.yaml"
  good_record fx-r001 "$kind" "$path" delete "scope: $scope" | manifest "$bm"
  run --manifest "$bm" --root "$r" --plugin-data "$pdata" --home "$mhome" --drive-d "$mdrive"
  assert_exit "case 28 ($label): rejected with exit 2" 2 "$RC"
}
bad_manifest_case "plugin-data undeclared subpath" plugin-data dir "arbitrary-dir"
bad_manifest_case "plugin-data traversal" plugin-data dir "../verdicts"
bad_manifest_case "plugin-data absolute" plugin-data dir "/verdicts"
bad_manifest_case "plugin-data dot" plugin-data dir "."
bad_manifest_case "plugin-data tilde" plugin-data dir "${T}/verdicts"
bad_manifest_case "plugin-data backslash" plugin-data dir 'verdicts\dir'
bad_manifest_case "plugin-data line kind" plugin-data line verdicts
bad_manifest_case "machine-ledger home root ~" machine-ledger dir "$T"
bad_manifest_case "machine-ledger home root ~/" machine-ledger dir "${T}/"
bad_manifest_case "machine-ledger drive root D:\\" machine-ledger dir "D:\\"
bad_manifest_case "machine-ledger drive root D:" machine-ledger dir 'D:'
bad_manifest_case "machine-ledger traversal" machine-ledger dir "${T}/.work/../other"
bad_manifest_case "machine-ledger undeclared home dir" machine-ledger dir "${T}/.work"
bad_manifest_case "machine-ledger undeclared drive" machine-ledger dir 'C:\.work'
bad_manifest_case "machine-ledger file kind" machine-ledger file "${T}/.work/running-retros"
bad_manifest_case "unknown scope" bogus dir verdicts

outside="$TEST_TMPDIR/outside-precious"
mkdir -p "$outside"
printf 'keep\n' >"$outside/precious.txt"
ln -s "$outside" "$pdata/verdicts"
m_pd="$TEST_TMPDIR/pd-only.yaml"
good_record fx-r001 dir verdicts delete 'scope: plugin-data' | manifest "$m_pd"
run --manifest "$m_pd" --root "$r" --plugin-data "$pdata" --clean fx-r001 --apply
assert_exit "case 29: symlink target in plugin-data is refused (exit 2)" 2 "$RC"
if [[ -f "$outside/precious.txt" ]]; then pass "case 29: outside target untouched"; else fail "case 29: outside target untouched" "deleted"; fi
rm -f "$pdata/verdicts"

m_hl="$TEST_TMPDIR/hl-only.yaml"
good_record fx-r001 dir "${T}/.work/running-retros" delete 'scope: machine-ledger' | manifest "$m_hl"
symhome="$TEST_TMPDIR/sym-home"
mkdir -p "$symhome"
ln -s "$outside" "$symhome/.work"
mkdir -p "$outside/running-retros"
run --manifest "$m_hl" --root "$r" --home "$symhome" --clean fx-r001 --apply
assert_exit "case 29: symlinked intermediate parent (.work -> outside) is refused (exit 2)" 2 "$RC"
if [[ -d "$outside/running-retros" ]]; then pass "case 29: symlinked parent target untouched"; else fail "case 29: symlinked parent target untouched" "deleted"; fi
rm -rf "$outside/running-retros"

run --manifest "$m_pd" --root "$r" --plugin-data "$mhome" --home "$mhome" --clean fx-r001 --apply
assert_exit "case 29: --plugin-data equal to HOME is refused (exit 2)" 2 "$RC"
run --manifest "$m_pd" --root "$r" --plugin-data "/" --clean fx-r001 --apply
assert_exit "case 29: --plugin-data equal to / is refused (exit 2)" 2 "$RC"
m_dl="$TEST_TMPDIR/dl-only.yaml"
good_record fx-r001 dir 'D:\.work' delete 'scope: machine-ledger' | manifest "$m_dl"
run --manifest "$m_dl" --root "$r" --drive-d "/" --clean fx-r001 --apply
assert_exit "case 29: --drive-d equal to / is refused (exit 2)" 2 "$RC"
run --manifest "$m_dl" --root "$r" --drive-d "$mhome" --home "$mhome" --clean fx-r001 --apply
assert_exit "case 29: --drive-d equal to HOME is refused (exit 2)" 2 "$RC"

OUT="$(CLAUDE_PLUGIN_DATA="" bash "$SCRIPT" --manifest "$m_pd" --root "$r" 2>"$TEST_TMPDIR/err")"
RC=$?
ERR="$(cat "$TEST_TMPDIR/err")"
assert_exit "case 30: unset CLAUDE_PLUGIN_DATA exits 0 on detect" 0 "$RC"
assert_contains "case 30: skipped reason noted on stderr" "$ERR" "skipped:"
OUT="$(CLAUDE_PLUGIN_DATA="" bash "$SCRIPT" --manifest "$m_pd" --root "$r" --clean fx-r001 --apply 2>"$TEST_TMPDIR/err")"
RC=$?
assert_exit "case 30: unset CLAUDE_PLUGIN_DATA exits 2 on --clean --apply" 2 "$RC"

git_fleet_home="$TEST_TMPDIR/git-fleet-home"
mkdir -p "$git_fleet_home/claude-fleet/.work/running-retros"
if command -v git >/dev/null 2>&1; then
  git -C "$git_fleet_home/claude-fleet" init -q 2>/dev/null
else
  mkdir -p "$git_fleet_home/claude-fleet/.git"
fi
printf 'live\n' >"$git_fleet_home/claude-fleet/.work/running-retros/live.md"
m_gf="$TEST_TMPDIR/git-fleet.yaml"
good_record fx-r001 dir "${T}/claude-fleet/.work/running-retros" delete 'scope: machine-ledger' | manifest "$m_gf"
run --manifest "$m_gf" --root "$r" --home "$git_fleet_home"
assert_exit "case 31: machine-ledger under a Git checkout exits 0 on detect" 0 "$RC"
assert_eq "case 31: no row emitted for live Git checkout ledger" "" "$OUT"
assert_contains "case 31: stderr notes Git checkout skip" "$ERR" "fx-r001: skipped:"
run --manifest "$m_gf" --root "$r" --home "$git_fleet_home" --clean fx-r001 --apply
assert_exit "case 31: --clean --apply refuses live Git checkout ledger (exit 2)" 2 "$RC"
run --manifest "$m_gf" --root "$r" --home "$git_fleet_home" --apply
assert_exit "case 31: batch --apply finds nothing to remove (exit 1)" 1 "$RC"
if [[ -f "$git_fleet_home/claude-fleet/.work/running-retros/live.md" ]]; then
  pass "case 31: live Git checkout ledger remains intact"
else
  fail "case 31: live Git checkout ledger remains intact" "deleted"
fi

pd_clean="$TEST_TMPDIR/plugin-data-clean"
mkdir -p "$pd_clean"
printf 'current\n' >"$pd_clean/hook-telemetry-sink.sh"
m_pc="$TEST_TMPDIR/plugin-data-clean.yaml"
good_record fx-r001 file hook-telemetry-sink.sh migrate 'scope: plugin-data' 'content_match: ^legacy$' 'successor: s' | manifest "$m_pc"
run --manifest "$m_pc" --root "$r" --plugin-data "$pd_clean" --clean fx-r001 --apply
assert_exit "case 32: machine-scope migrate without --i-migrated exits 2" 2 "$RC"
assert_contains "case 32: refusal names the successor" "$ERR" "successor: s"
run --manifest "$m_pc" --root "$r" --plugin-data "$pd_clean" --clean fx-r001 --apply --i-migrated
assert_exit "case 32: machine-scope file whose content does not match exits 1" 1 "$RC"
assert_eq "case 32: it is reported as nothing present" \
  "check-retirements: fx-r001: nothing present at hook-telemetry-sink.sh to clean." "$ERR"

report_and_exit
