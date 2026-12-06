#!/usr/bin/env bash
# test-scope: plugins/instruction-placement/scripts/check-rule-globs.sh plugins/instruction-placement/scripts/glob-tools.sh plugins/instruction-placement/scripts/lib/discover.sh
# fixture-isolation-scope: this suite builds git fixtures and clears inherited git env
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG CLAUDECODE AI_AGENT
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/check-rule-globs.sh"

# shellcheck source=../lib/test-helpers.sh
source "$SCRIPT_DIR/../lib/test-helpers.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

commit_all() {
  git -C "$1" -c user.email=t@example.invalid -c user.name=t add -A >/dev/null 2>&1
  git -C "$1" -c user.email=t@example.invalid -c user.name=t commit -qm "${2:-t}" --no-verify >/dev/null 2>&1
}

new_repo() {
  local dir
  dir="$(mktemp -d "$TMP/repo.XXXX")"
  git -C "$dir" init -q -b main .
  git -C "$dir" config user.email t@example.invalid
  git -C "$dir" config user.name t
  printf '%s' "$dir"
}

write_rule() {
  local repo="$1" rel="$2" pat="$3"
  mkdir -p "$repo/$(dirname "$rel")"
  printf -- '---\npaths:\n  - "%s"\n---\n\n# Rule\n' "$pat" >"$repo/$rel"
}

out="$(bash "$SCRIPT" --help 2>&1)"
assert_contains "--help prints usage" "$out" "check-rule-globs.sh"

bash "$SCRIPT" >/dev/null 2>&1
assert_eq "no arguments is a usage error" "2" "$?"

bash "$SCRIPT" --base main --staged >/dev/null 2>&1
assert_eq "mutually exclusive modes exit 2" "2" "$?"

bash "$SCRIPT" --staged --head HEAD >/dev/null 2>&1
assert_eq "--head without --base exits 2" "2" "$?"

bash "$SCRIPT" --base >/dev/null 2>&1
assert_eq "--base without a ref exits 2" "2" "$?"

bash "$SCRIPT" --staged --breadth-max nope >/dev/null 2>&1
assert_eq "non-integer --breadth-max exits 2" "2" "$?"

bash "$SCRIPT" --staged --root /nonexistent-path-xyz >/dev/null 2>&1
assert_eq "nonexistent --root exits 2" "2" "$?"

# 1. Fixture where a commit renames the only file a rule glob matched -> FAILS naming rule and pattern
r1="$(new_repo)"
mkdir -p "$r1/src"
printf 'export const a = 1;\n' >"$r1/src/only.ts"
write_rule "$r1" ".claude/rules/ts.md" "src/**/*.ts"
commit_all "$r1" base
base1="$(git -C "$r1" rev-parse HEAD)"

git -C "$r1" mv src/only.ts src/only.js
commit_all "$r1" rename

out="$(bash "$SCRIPT" --base "$base1" --root "$r1" 2>&1)"
rc=$?
assert_eq "renaming the only matching file fails" "1" "$rc"
assert_contains "failure names the rule file" "$out" ".claude/rules/ts.md"
assert_contains "failure names the broken pattern" "$out" "src/**/*.ts"
assert_contains "failure reports zero-match transition" "$out" "became zero-match (was ok)"

# 1b. Deleting the only matching file also fails
r1b="$(new_repo)"
mkdir -p "$r1b/src"
printf 'x\n' >"$r1b/src/only.ts"
write_rule "$r1b" ".claude/rules/ts.md" "src/**/*.ts"
commit_all "$r1b" base
base1b="$(git -C "$r1b" rev-parse HEAD)"

git -C "$r1b" rm -q src/only.ts
commit_all "$r1b" delete

out="$(bash "$SCRIPT" --base "$base1b" --root "$r1b" 2>&1)"
rc=$?
assert_eq "deleting the only matching file fails" "1" "$rc"
assert_contains "delete failure names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/**/*.ts' became zero-match"

# 1c. Editing a rule to a bad-bracket pattern fails
r1c="$(new_repo)"
mkdir -p "$r1c/src"
printf 'x\n' >"$r1c/src/only.ts"
write_rule "$r1c" ".claude/rules/ts.md" "src/**/*.ts"
commit_all "$r1c" base
base1c="$(git -C "$r1c" rev-parse HEAD)"

write_rule "$r1c" ".claude/rules/ts.md" "src/[unclosed/**/*.ts"
commit_all "$r1c" bad-bracket

out="$(bash "$SCRIPT" --base "$base1c" --root "$r1c" 2>&1)"
rc=$?
assert_eq "editing a rule to bad-bracket fails" "1" "$rc"
assert_contains "bad-bracket failure names rule" "$out" ".claude/rules/ts.md"
assert_contains "bad-bracket failure names pattern and status" "$out" "src/[unclosed/**/*.ts' is bad-bracket"

# 1d. Adding a new rule with a zero-match pattern fails
r1d="$(new_repo)"
mkdir -p "$r1d/src"
printf 'x\n' >"$r1d/src/a.ts"
commit_all "$r1d" base
base1d="$(git -C "$r1d" rev-parse HEAD)"

write_rule "$r1d" ".claude/rules/rust.md" "crates/**/*.rs"
commit_all "$r1d" new-broken-rule

out="$(bash "$SCRIPT" --base "$base1d" --root "$r1d" 2>&1)"
rc=$?
assert_eq "adding a new rule with zero-match fails" "1" "$rc"
assert_contains "new rule failure names rule and pattern" "$out" ".claude/rules/rust.md:1: paths glob 'crates/**/*.rs' is zero-match"

# 2. Fixture where a glob is already zero-match on base -> PASSES
r2="$(new_repo)"
mkdir -p "$r2/src" "$r2/other"
printf 'x\n' >"$r2/src/a.ts"
printf 'y\n' >"$r2/other/old.txt"
write_rule "$r2" ".claude/rules/stale.md" "nowhere/**/*.rs"
write_rule "$r2" ".claude/rules/ts.md" "src/**/*.ts"
commit_all "$r2" base
base2="$(git -C "$r2" rev-parse HEAD)"

git -C "$r2" rm -q other/old.txt
commit_all "$r2" delete-unrelated

out="$(bash "$SCRIPT" --base "$base2" --root "$r2" 2>&1)"
rc=$?
assert_eq "pre-existing zero-match on base passes" "0" "$rc"
assert_eq "pre-existing zero-match produces no output" "" "$out"

# 2b. Pre-existing zero-match plus a newly broken glob fails naming only the newly broken one
git -C "$r2" mv src/a.ts src/a.js
commit_all "$r2" break-live

out="$(bash "$SCRIPT" --base "$base2" --root "$r2" 2>&1)"
rc=$?
assert_eq "pre-existing zero-match alongside a newly broken glob fails" "1" "$rc"
assert_contains "reports the newly broken rule" "$out" ".claude/rules/ts.md"
if [[ "$out" == *"stale.md"* ]]; then
  fail "does not report the pre-existing zero-match rule" "no stale.md" "$out"
else
  pass "does not report the pre-existing zero-match rule"
fi

# 3. Commit with no deletes, renames, or .claude/rules/ changes skips without invoking glob-tools.sh
STUB_DIR="$TMP/stub-skip"
mkdir -p "$STUB_DIR"
cp "$SCRIPT" "$STUB_DIR/check-rule-globs.sh"
printf '#!/usr/bin/env bash\necho INVOKED >"%s/glob-tools.ran"\nexit 2\n' "$TMP" >"$STUB_DIR/glob-tools.sh"
chmod +x "$STUB_DIR/glob-tools.sh"

r3="$(new_repo)"
mkdir -p "$r3/src"
printf 'x\n' >"$r3/src/a.ts"
write_rule "$r3" ".claude/rules/stale.md" "nowhere/**/*.rs"
commit_all "$r3" base
base3="$(git -C "$r3" rev-parse HEAD)"

printf 'y\n' >"$r3/src/b.ts"
printf 'changed\n' >>"$r3/src/a.ts"
commit_all "$r3" add-and-modify-only

rm -f "$TMP/glob-tools.ran"
out="$(bash "$STUB_DIR/check-rule-globs.sh" --base "$base3" --root "$r3" 2>&1)"
rc=$?
assert_eq "commit with no deletes, renames, or rules changes exits 0" "0" "$rc"
assert_eq "skipped run has no output" "" "$out"
if [[ -e "$TMP/glob-tools.ran" ]]; then
  fail "skipped run does not invoke glob-tools.sh" "not invoked" "glob-tools.sh ran"
else
  pass "skipped run does not invoke glob-tools.sh"
fi

# 4. Nested .claude/rules/ transition fails naming nested rule
r4="$(new_repo)"
mkdir -p "$r4/packages/foo/src"
printf 'x\n' >"$r4/packages/foo/src/a.ts"
write_rule "$r4" "packages/foo/.claude/rules/pkg.md" "src/*.ts"
commit_all "$r4" base
base4="$(git -C "$r4" rev-parse HEAD)"

git -C "$r4" mv packages/foo/src/a.ts packages/foo/src/a.js
commit_all "$r4" rename-nested

out="$(bash "$SCRIPT" --base "$base4" --root "$r4" 2>&1)"
rc=$?
assert_eq "nested rule broken by rename fails" "1" "$rc"
assert_contains "nested rule failure names nested path and pattern" "$out" "packages/foo/.claude/rules/pkg.md:1: paths glob 'src/*.ts' became zero-match"

# 5. --staged mode checks staged index against HEAD, and unborn HEAD fails invalid staged rule
r5="$(new_repo)"
mkdir -p "$r5/src"
printf 'x\n' >"$r5/src/a.ts"
write_rule "$r5" ".claude/rules/ts.md" "src/**/*.ts"
commit_all "$r5" base

printf 'new\n' >"$r5/src/b.ts"
git -C "$r5" add src/b.ts
rm -f "$TMP/glob-tools.ran"
out="$(bash "$STUB_DIR/check-rule-globs.sh" --staged --root "$r5" 2>&1)"
rc=$?
assert_eq "--staged with only added non-rule file exits 0" "0" "$rc"
if [[ -e "$TMP/glob-tools.ran" ]]; then
  fail "--staged fast skip does not invoke glob-tools.sh" "not invoked" "glob-tools.sh ran"
else
  pass "--staged fast skip does not invoke glob-tools.sh"
fi
git -C "$r5" reset -q HEAD src/b.ts
rm -f "$r5/src/b.ts"

git -C "$r5" mv src/a.ts src/a.js
out="$(bash "$SCRIPT" --staged --root "$r5" 2>&1)"
rc=$?
assert_eq "--staged catches staged rename breaking rule glob" "1" "$rc"
assert_contains "--staged names broken rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/**/*.ts' became zero-match"

r_init="$(new_repo)"
write_rule "$r_init" ".claude/rules/init.md" "nowhere/**/*.rs"
git -C "$r_init" add .claude/rules/init.md
out="$(bash "$SCRIPT" --staged --root "$r_init" 2>&1)"
rc=$?
assert_eq "--staged on unborn HEAD fails newly staged zero-match rule" "1" "$rc"
assert_contains "--staged unborn HEAD names rule and pattern" "$out" ".claude/rules/init.md:1: paths glob 'nowhere/**/*.rs' is zero-match"

# 6. --worktree mode catches unstaged deletion breaking a rule glob
r6="$(new_repo)"
mkdir -p "$r6/src"
printf 'x\n' >"$r6/src/a.ts"
write_rule "$r6" ".claude/rules/ts.md" "src/**/*.ts"
commit_all "$r6" base

rm "$r6/src/a.ts"
out="$(bash "$SCRIPT" --worktree --root "$r6" 2>&1)"
rc=$?
assert_eq "--worktree catches unstaged deletion breaking rule glob" "1" "$rc"
assert_contains "--worktree names broken rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/**/*.ts' became zero-match"

# 7. Fail-closed if glob-tools.sh exits 2
STUB_FAIL="$TMP/stub-fail"
mkdir -p "$STUB_FAIL"
cp "$SCRIPT" "$STUB_FAIL/check-rule-globs.sh"
printf '#!/usr/bin/env bash\necho "glob-tools: boom" >&2\nexit 2\n' >"$STUB_FAIL/glob-tools.sh"
chmod +x "$STUB_FAIL/glob-tools.sh"

out="$(bash "$STUB_FAIL/check-rule-globs.sh" --base "$base1" --root "$r1" 2>&1)"
rc=$?
assert_eq "glob-tools exit 2 fails closed" "1" "$rc"
assert_contains "glob-tools stderr is shown" "$out" "glob-tools: boom"

printf '\n%d case(s), %d failure(s)\n' "$CASE_NUM" "$FAILED"
[[ $FAILED -eq 0 ]] || exit 1
exit 0
