#!/usr/bin/env bash
# test-scope: plugins/instruction-placement/scripts/check-rule-globs.sh plugins/instruction-placement/scripts/glob-tools.sh plugins/instruction-placement/scripts/lib/discover.sh plugins/instruction-placement/scripts/lib/rule-frontmatter.awk
# fixture-isolation-scope: this suite builds git fixtures and clears inherited git env
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG CLAUDECODE AI_AGENT
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/check-rule-globs.sh"

# shellcheck source=../lib/test-helpers.sh
source "$SCRIPT_DIR/../lib/test-helpers.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

commit_all() {
  git -C "$1" -c user.email=t@example.invalid -c user.name=t add -A >/dev/null 2>&1
  git -C "$1" -c user.email=t@example.invalid -c user.name=t commit -qm "${2:-t}" --no-verify >/dev/null 2>&1
}

new_repo() {
  local dir
  dir="$(mktemp -d "$TMP/repo.XXXX")" || exit 2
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

r1="$(new_repo)" || exit 2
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

r1b="$(new_repo)" || exit 2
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

r1c="$(new_repo)" || exit 2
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

r1d="$(new_repo)" || exit 2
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

r2="$(new_repo)" || exit 2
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

STUB_DIR="$TMP/stub-skip"
mkdir -p "$STUB_DIR"
cp "$SCRIPT" "$STUB_DIR/check-rule-globs.sh"
printf '#!/usr/bin/env bash\necho INVOKED >"%s/glob-tools.ran"\nexit 2\n' "$TMP" >"$STUB_DIR/glob-tools.sh"
chmod +x "$STUB_DIR/glob-tools.sh"

r3="$(new_repo)" || exit 2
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

r4="$(new_repo)" || exit 2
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

r5="$(new_repo)" || exit 2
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

r_init="$(new_repo)" || exit 2
write_rule "$r_init" ".claude/rules/init.md" "nowhere/**/*.rs"
git -C "$r_init" add .claude/rules/init.md
out="$(bash "$SCRIPT" --staged --root "$r_init" 2>&1)"
rc=$?
assert_eq "--staged on unborn HEAD fails newly staged zero-match rule" "1" "$rc"
assert_contains "--staged unborn HEAD names rule and pattern" "$out" ".claude/rules/init.md:1: paths glob 'nowhere/**/*.rs' is zero-match"

r6="$(new_repo)" || exit 2
mkdir -p "$r6/src"
printf 'x\n' >"$r6/src/a.ts"
write_rule "$r6" ".claude/rules/ts.md" "src/**/*.ts"
commit_all "$r6" base

rm "$r6/src/a.ts"
out="$(bash "$SCRIPT" --worktree --root "$r6" 2>&1)"
rc=$?
assert_eq "--worktree catches unstaged deletion breaking rule glob" "1" "$rc"
assert_contains "--worktree names broken rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/**/*.ts' became zero-match"

r_exp="$(new_repo)" || exit 2
mkdir -p "$r_exp/src" "$r_exp/other"
printf '.claude export-ignore\n' >"$r_exp/.gitattributes"
printf 'x\n' >"$r_exp/src/a.ts"
printf 'y\n' >"$r_exp/other/old.txt"
write_rule "$r_exp" ".claude/rules/ts.md" "src/*.ts"
write_rule "$r_exp" ".claude/rules/stale.md" "nowhere/**/*.rs"
commit_all "$r_exp" base
base_exp="$(git -C "$r_exp" rev-parse HEAD)"

git -C "$r_exp" rm -q other/old.txt
out="$(bash "$SCRIPT" --staged --root "$r_exp" 2>&1)"
rc=$?
assert_eq "export-ignore preserves pre-existing zero-match on base in --staged" "0" "$rc"

git -C "$r_exp" rm -q src/a.ts
commit_all "$r_exp" delete-ts
out="$(bash "$SCRIPT" --base "$base_exp" --root "$r_exp" 2>&1)"
rc=$?
assert_eq "export-ignore does not omit rule files in --base" "1" "$rc"
assert_contains "export-ignore failure names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/*.ts' became zero-match"

r_symfile="$(new_repo)" || exit 2
mkdir -p "$r_symfile/src" "$r_symfile/.claude/rules"
printf 'x\n' >"$r_symfile/src/a.ts"
printf -- '---\npaths:\n  - "src/*.ts"\n---\n\n# Shared\n' >"$r_symfile/shared.md"
ln -s "../../shared.md" "$r_symfile/.claude/rules/ts.md"
commit_all "$r_symfile" base
base_symfile="$(git -C "$r_symfile" rev-parse HEAD)"

git -C "$r_symfile" rm -q src/a.ts
out="$(bash "$SCRIPT" --staged --root "$r_symfile" 2>&1)"
rc=$?
assert_eq "symlinked rule file fails in --staged when matching file deleted" "1" "$rc"
assert_contains "symlinked rule file --staged names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/*.ts' became zero-match"

commit_all "$r_symfile" delete-ts
out="$(bash "$SCRIPT" --base "$base_symfile" --root "$r_symfile" 2>&1)"
rc=$?
assert_eq "symlinked rule file fails in --base when matching file deleted" "1" "$rc"
assert_contains "symlinked rule file --base names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/*.ts' became zero-match"

r_symedit="$(new_repo)" || exit 2
mkdir -p "$r_symedit/src" "$r_symedit/.claude/rules"
printf 'x\n' >"$r_symedit/src/a.ts"
printf -- '---\npaths:\n  - "src/*.ts"\n---\n\n# Shared\n' >"$r_symedit/shared.md"
ln -s "../../shared.md" "$r_symedit/.claude/rules/ts.md"
commit_all "$r_symedit" base
base_symedit="$(git -C "$r_symedit" rev-parse HEAD)"

printf -- '---\npaths:\n  - "src/[bad/*.ts"\n---\n\n# Shared\n' >"$r_symedit/shared.md"
commit_all "$r_symedit" edit-target
out="$(bash "$SCRIPT" --base "$base_symedit" --root "$r_symedit" 2>&1)"
rc=$?
assert_eq "editing a symlinked rule target to bad-bracket fails" "1" "$rc"
assert_contains "edited symlink target names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/[bad/*.ts' is bad-bracket"

r_symdir="$(new_repo)" || exit 2
mkdir -p "$r_symdir/src" "$r_symdir/shared-rules" "$r_symdir/.claude"
printf 'x\n' >"$r_symdir/src/a.ts"
printf -- '---\npaths:\n  - "src/*.ts"\n---\n\n# Dir Shared\n' >"$r_symdir/shared-rules/ts.md"
ln -s "../shared-rules" "$r_symdir/.claude/rules"
commit_all "$r_symdir" base
base_symdir="$(git -C "$r_symdir" rev-parse HEAD)"

git -C "$r_symdir" rm -q src/a.ts
out="$(bash "$SCRIPT" --staged --root "$r_symdir" 2>&1)"
rc=$?
assert_eq "symlinked .claude/rules directory fails in --staged when matching file deleted" "1" "$rc"
assert_contains "symlinked .claude/rules dir --staged names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/*.ts' became zero-match"

commit_all "$r_symdir" delete-ts
out="$(bash "$SCRIPT" --base "$base_symdir" --root "$r_symdir" 2>&1)"
rc=$?
assert_eq "symlinked .claude/rules directory fails in --base when matching file deleted" "1" "$rc"
assert_contains "symlinked .claude/rules dir --base names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/*.ts' became zero-match"

r_alias="$(new_repo)" || exit 2
mkdir -p "$r_alias/src" "$r_alias/.claude/rules" "$r_alias/packages/foo/.claude/rules"
printf 'x\n' >"$r_alias/src/a.ts"
write_rule "$r_alias" ".claude/rules/ts.md" "src/*.ts"
commit_all "$r_alias" base
base_alias="$(git -C "$r_alias" rev-parse HEAD)"

_up="../"
ln -s "${_up}${_up}${_up}${_up}.claude/rules/ts.md" "$r_alias/packages/foo/.claude/rules/ts.md"
git -C "$r_alias" add packages/foo/.claude/rules/ts.md
out="$(bash "$SCRIPT" --staged --root "$r_alias" 2>&1)"
rc=$?
assert_eq "nested symlink alias to valid root rule passes in --staged" "0" "$rc"
assert_eq "nested symlink alias in --staged produces no output" "" "$out"

commit_all "$r_alias" add-nested-alias
out="$(bash "$SCRIPT" --base "$base_alias" --root "$r_alias" 2>&1)"
rc=$?
assert_eq "nested symlink alias to valid root rule passes in --base" "0" "$rc"
assert_eq "nested symlink alias in --base produces no output" "" "$out"

r_twolink="$(new_repo)" || exit 2
mkdir -p "$r_twolink/src" "$r_twolink/config" "$r_twolink/shared-rules"
printf 'x\n' >"$r_twolink/src/a.ts"
printf -- '---\npaths:\n  - "src/*.ts"\n---\n\n# Two-link rule\n' >"$r_twolink/shared-rules/ts.md"
ln -s "config" "$r_twolink/.claude"
ln -s "../shared-rules" "$r_twolink/config/rules"
commit_all "$r_twolink" base
base_twolink="$(git -C "$r_twolink" rev-parse HEAD)"

git -C "$r_twolink" rm -q src/a.ts
out="$(bash "$SCRIPT" --staged --root "$r_twolink" 2>&1)"
rc=$?
assert_eq "two-link .claude -> config and config/rules -> ../shared-rules fails in --staged" "1" "$rc"
assert_contains "two-link --staged names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/*.ts' became zero-match"

commit_all "$r_twolink" delete-ts
out="$(bash "$SCRIPT" --base "$base_twolink" --root "$r_twolink" 2>&1)"
rc=$?
assert_eq "two-link .claude -> config and config/rules -> ../shared-rules fails in --base" "1" "$rc"
assert_contains "two-link --base names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/*.ts' became zero-match"

r_mid="$(new_repo)" || exit 2
mkdir -p "$r_mid/src" "$r_mid/shared/rules" "$r_mid/.claude/rules"
printf 'x\n' >"$r_mid/src/a.ts"
printf -- '---\npaths:\n  - "src/*.ts"\n---\n\n# Intermediate symlink rule\n' >"$r_mid/shared/rules/ts.md"
ln -s "shared" "$r_mid/alias"
ln -s "../../alias/rules/ts.md" "$r_mid/.claude/rules/ts.md"
commit_all "$r_mid" base
base_mid="$(git -C "$r_mid" rev-parse HEAD)"

git -C "$r_mid" rm -q src/a.ts
out="$(bash "$SCRIPT" --staged --root "$r_mid" 2>&1)"
rc=$?
assert_eq "intermediate symlinked directory alias -> shared fails in --staged when matching file deleted" "1" "$rc"
assert_contains "intermediate symlink --staged names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/*.ts' became zero-match"

commit_all "$r_mid" delete-ts
out="$(bash "$SCRIPT" --base "$base_mid" --root "$r_mid" 2>&1)"
rc=$?
assert_eq "intermediate symlinked directory alias -> shared fails in --base when matching file deleted" "1" "$rc"
assert_contains "intermediate symlink --base names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/*.ts' became zero-match"

r_midedit="$(new_repo)" || exit 2
mkdir -p "$r_midedit/src" "$r_midedit/shared/rules" "$r_midedit/.claude/rules"
printf 'x\n' >"$r_midedit/src/a.ts"
printf -- '---\npaths:\n  - "src/*.ts"\n---\n\n# Intermediate symlink edit rule\n' >"$r_midedit/shared/rules/ts.md"
ln -s "shared" "$r_midedit/alias"
ln -s "../../alias/rules/ts.md" "$r_midedit/.claude/rules/ts.md"
commit_all "$r_midedit" base
base_midedit="$(git -C "$r_midedit" rev-parse HEAD)"

printf -- '---\npaths:\n  - "src/[bad/*.ts"\n---\n\n# Intermediate symlink edit rule\n' >"$r_midedit/shared/rules/ts.md"
git -C "$r_midedit" add shared/rules/ts.md
out="$(bash "$SCRIPT" --staged --root "$r_midedit" 2>&1)"
rc=$?
assert_eq "editing target through intermediate symlink fails in --staged" "1" "$rc"
assert_contains "edited target through intermediate symlink --staged names rule" "$out" ".claude/rules/ts.md:1: paths glob 'src/[bad/*.ts' is bad-bracket"

commit_all "$r_midedit" edit-target
out="$(bash "$SCRIPT" --base "$base_midedit" --root "$r_midedit" 2>&1)"
rc=$?
assert_eq "editing target through intermediate symlink fails in --base" "1" "$rc"
assert_contains "edited target through intermediate symlink --base names rule" "$out" ".claude/rules/ts.md:1: paths glob 'src/[bad/*.ts' is bad-bracket"

r_middir="$(new_repo)" || exit 2
mkdir -p "$r_middir/src" "$r_middir/shared/rules" "$r_middir/.claude"
printf 'x\n' >"$r_middir/src/a.ts"
printf -- '---\npaths:\n  - "src/*.ts"\n---\n\n# Intermediate dir symlink rule\n' >"$r_middir/shared/rules/ts.md"
ln -s "shared" "$r_middir/alias"
ln -s "../alias/rules" "$r_middir/.claude/rules"
commit_all "$r_middir" base
base_middir="$(git -C "$r_middir" rev-parse HEAD)"

git -C "$r_middir" rm -q src/a.ts
out="$(bash "$SCRIPT" --staged --root "$r_middir" 2>&1)"
rc=$?
assert_eq "symlinked .claude/rules through intermediate alias -> shared fails in --staged" "1" "$rc"
assert_contains "intermediate dir symlink --staged names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/*.ts' became zero-match"

commit_all "$r_middir" delete-ts
out="$(bash "$SCRIPT" --base "$base_middir" --root "$r_middir" 2>&1)"
rc=$?
assert_eq "symlinked .claude/rules through intermediate alias -> shared fails in --base" "1" "$rc"
assert_contains "intermediate dir symlink --base names rule and pattern" "$out" ".claude/rules/ts.md:1: paths glob 'src/*.ts' became zero-match"

r_loop="$(new_repo)" || exit 2
mkdir -p "$r_loop/src" "$r_loop/.claude/rules"
printf 'x\n' >"$r_loop/src/a.ts"
ln -s "b" "$r_loop/a"
ln -s "a" "$r_loop/b"
ln -s "../../a/rules/ts.md" "$r_loop/.claude/rules/ts.md"
commit_all "$r_loop" base
base_loop="$(git -C "$r_loop" rev-parse HEAD)"

git -C "$r_loop" rm -q src/a.ts
out="$(bash "$SCRIPT" --staged --root "$r_loop" 2>&1)"
rc=$?
assert_eq "intermediate symlink loop terminates cleanly without failing" "0" "$rc"
commit_all "$r_loop" delete-ts
out="$(bash "$SCRIPT" --base "$base_loop" --root "$r_loop" 2>&1)"
rc=$?
assert_eq "intermediate symlink loop in --base terminates cleanly" "0" "$rc"

fm_write() {
  mkdir -p "$1/.claude/rules"
  # shellcheck disable=SC2059
  printf -- "$3" >"$1/.claude/rules/$2.md"
}

r_fm="$(new_repo)" || exit 2
mkdir -p "$r_fm/src"
printf 'x\n' >"$r_fm/src/a.ts"
commit_all "$r_fm" base
base_fm="$(git -C "$r_fm" rev-parse HEAD)"

for key in globs applyTo alwaysApply path; do
  fm_write "$r_fm" "$key" "---\ndescription: Scoped by $key\n$key: \"src/**/*.ts\"\n---\n\n# Rule\n"
done
commit_all "$r_fm" ignored-keys
out="$(bash "$SCRIPT" --base "$base_fm" --root "$r_fm" 2>&1)"
rc=$?
assert_eq "rules scoped only by keys Claude Code ignores fail" "1" "$rc"
for key in globs applyTo alwaysApply path; do
  assert_contains "the $key rule is named with its key" "$out" \
    ".claude/rules/$key.md:3: front matter key '$key' is ignored by Claude Code"
done

r_fms="$(new_repo)" || exit 2
fm_write "$r_fms" globs '---\nglobs: "**/*.md"\n---\n\n# Rule\n'
git -C "$r_fms" add -A
out="$(bash "$SCRIPT" --staged --root "$r_fms" 2>&1)"
rc=$?
assert_eq "--staged fails a rule scoped by globs" "1" "$rc"
assert_contains "--staged names the globs rule and key" "$out" ".claude/rules/globs.md:2: front matter key 'globs'"

out="$(bash "$SCRIPT" --worktree --root "$r_fms" 2>&1)"
rc=$?
assert_eq "--worktree fails a rule scoped by globs" "1" "$rc"
assert_contains "--worktree names the globs rule and key" "$out" ".claude/rules/globs.md:2: front matter key 'globs'"

r_fmb="$(new_repo)" || exit 2
mkdir -p "$r_fmb/src"
printf 'x\n' >"$r_fmb/src/a.ts"
commit_all "$r_fmb" base
base_fmb="$(git -C "$r_fmb" rev-parse HEAD)"
fm_write "$r_fmb" broken '---\npaths: **/*.ts\n---\n\n# Rule\n'
commit_all "$r_fmb" unparsable
out="$(bash "$SCRIPT" --base "$base_fmb" --root "$r_fmb" 2>&1)"
rc=$?
assert_eq "unparsable front matter fails" "1" "$rc"
assert_contains "unparsable front matter names the file" "$out" \
  ".claude/rules/broken.md:2: front matter does not parse (plain value starts with * (an undefined YAML alias)"
if [[ "$out" == *"ignored by Claude Code"* ]]; then
  fail "an unparsable rule reports no ignored key" "no key finding" "$out"
else
  pass "an unparsable rule reports no ignored key"
fi

r_fmok="$(new_repo)" || exit 2
mkdir -p "$r_fmok/src"
printf 'x\n' >"$r_fmok/src/a.ts"
commit_all "$r_fmok" base
base_fmok="$(git -C "$r_fmok" rev-parse HEAD)"
fm_write "$r_fmok" scoped '---\ndescription: TypeScript rules\npaths:\n  - "src/**/*.ts"\n---\n\n# Rule\n'
fm_write "$r_fmok" both '---\npaths:\n  - "src/**/*.ts"\nglobs: "src/**/*.ts"\n---\n\n# Rule\n'
fm_write "$r_fmok" nested '---\ndescription: >\n  globs: are named here\n  path: too\n---\n\n# Rule\n'
fm_write "$r_fmok" aliased '---\nlabel: &label TypeScript\ndescription: *label\npaths:\n  - "src/**/*.ts"\n---\n\n# Rule\n'
commit_all "$r_fmok" readable
out="$(bash "$SCRIPT" --base "$base_fmok" --root "$r_fmok" 2>&1)"
rc=$?
assert_eq "paths and description pass, as does an ignored key beside paths" "0" "$rc"
assert_eq "readable front matter prints nothing" "" "$out"

r_fmpre="$(new_repo)" || exit 2
mkdir -p "$r_fmpre/src"
printf 'x\n' >"$r_fmpre/src/a.ts"
fm_write "$r_fmpre" legacy '---\nglobs: "src/**/*.ts"\n---\n\n# Rule\n'
commit_all "$r_fmpre" base
base_fmpre="$(git -C "$r_fmpre" rev-parse HEAD)"
printf '\nMore.\n' >>"$r_fmpre/.claude/rules/legacy.md"
commit_all "$r_fmpre" edit-legacy
out="$(bash "$SCRIPT" --base "$base_fmpre" --root "$r_fmpre" 2>&1)"
rc=$?
assert_eq "an ignored key already on base passes" "0" "$rc"
fm_write "$r_fmpre" legacy '---\nglobs: "src/**/*.ts"\napplyTo: "src/**/*.ts"\n---\n\n# Rule\n'
commit_all "$r_fmpre" add-key
out="$(bash "$SCRIPT" --base "$base_fmpre" --root "$r_fmpre" 2>&1)"
rc=$?
assert_eq "a new ignored key beside one already on base fails" "1" "$rc"
assert_contains "only the new key is reported" "$out" "front matter key 'applyTo'"
if [[ "$out" == *"'globs'"* ]]; then
  fail "the key already on base is not reported" "no globs finding" "$out"
else
  pass "the key already on base is not reported"
fi

STUB_FAIL="$TMP/stub-fail"
mkdir -p "$STUB_FAIL"
cp "$SCRIPT" "$STUB_FAIL/check-rule-globs.sh"
printf '#!/usr/bin/env bash\necho "glob-tools: boom" >&2\nexit 2\n' >"$STUB_FAIL/glob-tools.sh"
chmod +x "$STUB_FAIL/glob-tools.sh"

out="$(bash "$STUB_FAIL/check-rule-globs.sh" --base "$base1" --root "$r1" 2>&1)"
rc=$?
assert_eq "glob-tools exit 2 fails closed" "1" "$rc"
assert_contains "glob-tools stderr is shown" "$out" "glob-tools: boom"

write_rule "$TMP" "ext/rules/a.md" "nowhere/*.ts"
ln -s a.md "$TMP/ext/rules/b.md"
r_ext="$(new_repo)" || exit 2
printf 'a\n' >"$r_ext/a.txt"
commit_all "$r_ext" base
ln -s "../ext" "$r_ext/.claude"
git -C "$r_ext" add -A
out="$(bash "$SCRIPT" --staged --root "$r_ext" 2>&1)"
rc=$?
assert_eq "rules linked from outside the repository are checked" "1" "$rc"
assert_eq "two paths to one outside file report once" \
  ".claude/rules/a.md:1: paths glob 'nowhere/*.ts' is zero-match; fix the glob or retire the rule" "$out"

mkdir "$TMP/unsearchable"
out="$(cd "$TMP/unsearchable" && chmod 000 . && bash "$SCRIPT" --staged --root "$r_ext" 2>&1)"
rc=$?
chmod 700 "$TMP/unsearchable"
assert_eq "an unsearchable current directory does not change the exit code" "1" "$rc"
assert_eq "an unsearchable current directory does not change the output" \
  ".claude/rules/a.md:1: paths glob 'nowhere/*.ts' is zero-match; fix the glob or retire the rule" "$out"

NO_DISCOVER="$TMP/no-discover"
mkdir -p "$NO_DISCOVER" "$TMP/ext-empty"
cp "$SCRIPT" "$SCRIPT_DIR/glob-tools.sh" "$NO_DISCOVER/"
r_noext="$(new_repo)" || exit 2
ln -s "../ext-empty" "$r_noext/.claude"
git -C "$r_noext" add -A
out="$(bash "$NO_DISCOVER/check-rule-globs.sh" --staged --root "$r_noext" 2>&1)"
rc=$?
assert_eq "an outside directory without rules passes when discover.sh is missing" "0" "$rc"
assert_eq "an outside directory without rules prints nothing when discover.sh is missing" "" "$out"

printf '\n%d case(s), %d failure(s)\n' "$CASE_NUM" "$FAILED"
[[ $FAILED -eq 0 ]] || exit 1
exit 0
