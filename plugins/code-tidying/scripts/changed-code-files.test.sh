#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/changed-code-files.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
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
  printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3" >&2
}
assert_exit() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "exit $2" "exit $3"; fi
}
assert_equal() {
  if [[ "$2" == "$3" ]]; then pass "$1"; else fail "$1" "$2" "$3"; fi
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "contains: $3" "$2" ;;
  esac
}
assert_absent() {
  case "$2" in
    *"$3"*) fail "$1" "absent: $3" "present" ;;
    *) pass "$1" ;;
  esac
}

make_repo() {
  mkdir -p "$1"
  git -C "$1" init -q >/dev/null 2>&1
  git -C "$1" config user.email 'changed-code-files-test@example.invalid' >/dev/null 2>&1
  git -C "$1" config user.name 'changed-code-files-test' >/dev/null 2>&1
}

REPO="$TEST_TMPDIR/repo"
make_repo "$REPO"
printf 'base\n' >"$REPO/committed.ts"
printf 'base\n' >"$REPO/old.go"
printf 'base\n' >"$REPO/notes.txt"
git -C "$REPO" add -A >/dev/null 2>&1
git -C "$REPO" commit -qm base >/dev/null 2>&1

printf 'changed\n' >>"$REPO/committed.ts"
printf 'new\n' >"$REPO/untracked.py"
printf 'changed\n' >>"$REPO/notes.txt"
git -C "$REPO" mv old.go new.go >/dev/null 2>&1
mkdir "$REPO/newdir"
printf 'new\n' >"$REPO/newdir/inner.py"

out=$(cd "$REPO" && bash "$SCRIPT" 2>&1)
rc=$?
assert_exit "mixed tree exits 0" 0 "$rc"
assert_contains "modified code file listed" "$out" "committed.ts"
assert_contains "untracked code file listed" "$out" "untracked.py"
assert_contains "file in an untracked directory listed" "$out" "newdir/inner.py"
assert_contains "rename lists destination" "$out" "new.go"
assert_absent "rename origin excluded" "$out" "old.go"
assert_absent "non-code file excluded" "$out" "notes.txt"

out=$(cd "$REPO" && bash "$SCRIPT" 1 2>&1)
rc=$?
line_count=$(printf '%s\n' "$out" | grep -c .)
assert_exit "capped run exits 0" 0 "$rc"
assert_equal "cap of 1 emits 1 line" 1 "$line_count"

mkdir "$TEST_TMPDIR/no-awk"
printf '#!/usr/bin/env bash\nexit 127\n' >"$TEST_TMPDIR/no-awk/awk"
chmod +x "$TEST_TMPDIR/no-awk/awk"
out=$(cd "$REPO" && PATH="$TEST_TMPDIR/no-awk:$PATH" bash "$SCRIPT" 2>&1)
assert_contains "changed files are listed without a working awk" "$out" "committed.ts"

MANY="$TEST_TMPDIR/many"
make_repo "$MANY"
for i in $(seq 1 400); do printf 'x\n' >"$MANY/f$i.ts"; done
err=$(cd "$MANY" && trap '' PIPE && bash "$SCRIPT" 1 2>&1 >/dev/null)
out=$(cd "$MANY" && trap '' PIPE && bash "$SCRIPT" 1 2>/dev/null)
assert_equal "cap of 1 over 400 files emits 1 line" 1 "$(printf '%s\n' "$out" | grep -c .)"
assert_equal "cap closing the pipe writes nothing to stderr" "" "$err"

CLEAN="$TEST_TMPDIR/clean"
make_repo "$CLEAN"
printf 'base\n' >"$CLEAN/a.ts"
git -C "$CLEAN" add -A >/dev/null 2>&1
git -C "$CLEAN" commit -qm base >/dev/null 2>&1
out=$(cd "$CLEAN" && bash "$SCRIPT" 2>&1)
rc=$?
assert_exit "clean tree exits 0" 0 "$rc"
assert_equal "clean tree emits nothing" 0 "${#out}"

NOREPO="$TEST_TMPDIR/norepo"
mkdir -p "$NOREPO"
out=$(cd "$NOREPO" && GIT_CEILING_DIRECTORIES="$TEST_TMPDIR" bash "$SCRIPT" 2>&1)
rc=$?
assert_exit "outside a repo exits 1" 1 "$rc"

UNION="$TEST_TMPDIR/union"
make_repo "$UNION"
for ext in cs ts tsx js jsx py sh ps1 go rs java rb lua sql c h cpp hpp yaml yml toml mts cts mjs cjs pyi bash psm1 awk css scss html htm xml jsonc psd1 kt cc csproj props targets tmpl; do
  printf 'x\n' >"$UNION/f.$ext"
done
printf 'x\n' >"$UNION/notes.txt"
printf 'root = true\n' >"$UNION/.editorconfig"
printf '#!/usr/bin/env python3\n' >"$UNION/tool"
printf '#!/usr/bin/perl\n' >"$UNION/old"
printf '#!/bin/dash\n' >"$UNION/dsh"
out=$(cd "$UNION" && bash "$SCRIPT" 100 2>&1)
rc=$?
assert_exit "one file per extension exits 0" 0 "$rc"
lines=$'\n'"$out"$'\n'
for ext in cs ts tsx js jsx py sh ps1 go rs java rb lua sql c h cpp hpp yaml yml toml; do
  assert_contains "characterization: f.$ext listed" "$lines" $'\n'"f.$ext"$'\n'
done
for ext in mts cts mjs cjs pyi bash psm1 awk css scss html htm xml jsonc psd1 kt cc csproj props targets tmpl; do
  assert_contains "added extension: f.$ext listed" "$lines" $'\n'"f.$ext"$'\n'
done
assert_absent "a .txt file is still excluded" "$out" "notes.txt"
assert_contains "an extensionless python3 script is listed" "$lines" $'\n'"tool"$'\n'
assert_contains "a .editorconfig is listed" "$lines" $'\n'".editorconfig"$'\n'
assert_absent "a perl script is excluded" "$lines" $'\n'"old"$'\n'
assert_contains "an extensionless dash script is listed" "$lines" $'\n'"dsh"$'\n'
assert_equal "45 code files listed" 45 "$(printf '%s\n' "$out" | grep -c .)"

LONE="$TEST_TMPDIR/lone"
mkdir -p "$LONE"
cp "$SCRIPT" "$LONE/changed-code-files.sh"
out=$(cd "$UNION" && bash "$LONE/changed-code-files.sh" 100 2>&1)
rc=$?
assert_exit "a missing extension list exits 4" 4 "$rc"
assert_contains "the missing list's path is named" "$out" "$LONE/code-extensions.txt"
assert_absent "no code file is listed without the list" "$out" "f.py"
assert_absent "only the script's own message is printed" "$out" "No such file"

if [[ "$FAILED" -eq 0 ]]; then
  printf '\nAll %d checks passed.\n' "$CASE_NUM"
  exit 0
fi
printf '\n%d/%d checks failed.\n' "$FAILED" "$CASE_NUM" >&2
exit 1
