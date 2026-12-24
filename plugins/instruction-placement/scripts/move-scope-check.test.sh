#!/usr/bin/env bash
# fixture-isolation-scope: this suite builds git fixtures and clears inherited git env
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_PREFIX GIT_OBJECT_DIRECTORY GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/move-scope-check.sh"

# shellcheck source=../lib/test-helpers.sh
source "$SCRIPT_DIR/../lib/test-helpers.sh"

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

new_repo() {
  local dir
  dir="$(mktemp -d "$TMP/repo.XXXX")" || exit 2
  git -C "$dir" init -q -b main .
  git -C "$dir" config user.email t@example.invalid
  git -C "$dir" config user.name t
  mkdir -p "$dir/src" "$dir/billing"
  printf '# Project\n\n## Tests\n\nUse fixtures.\n' >"$dir/CLAUDE.md"
  printf 'code\n' >"$dir/src/app.ts"
  printf '# Billing\n' >"$dir/billing/README.md"
  git -C "$dir" add -A
  git -C "$dir" commit -qm init --no-verify
  printf '%s' "$dir"
}

check() {
  out="$(bash "$SCRIPT" check --root "$r" "$@" 2>&1)"
  rc=$?
}

out="$(bash "$SCRIPT" --help 2>&1)"
assert_contains "--help prints usage" "$out" "move-scope-check.sh"

r="$(new_repo)" || exit 2
check --source CLAUDE.md --destination .claude/rules/tests.md
assert_eq "a clean tree passes" "0" "$rc"

mkdir -p "$r/.claude/rules"
printf -- '---\npaths:\n  - "**/*.test.*"\n---\n\n# Tests\n' >"$r/.claude/rules/tests.md"
printf '# Project\n' >"$r/CLAUDE.md"
check --source CLAUDE.md --destination .claude/rules/tests.md --index CLAUDE.md
assert_eq "a rule move inside scope passes" "0" "$rc"
assert_contains "the pass names the touched paths" "$out" ".claude/rules/tests.md"

check --source ./CLAUDE.md --destination ./.claude/rules/tests.md
assert_eq "declared paths with ./ are normalized" "0" "$rc"

printf 'hacked\n' >>"$r/src/app.ts"
check --source CLAUDE.md --destination .claude/rules/tests.md --index CLAUDE.md
assert_eq "an out-of-scope edit fails" "1" "$rc"
assert_contains "the out-of-scope path is named" "$out" "out-of-scope src/app.ts"

git -C "$r" checkout -q -- src/app.ts
printf 'x\n' >"$r/.claude/settings.json"
check --source CLAUDE.md --destination .claude/rules/tests.md --index CLAUDE.md
assert_eq "an untracked out-of-scope file fails" "1" "$rc"
assert_contains "the untracked path is named" "$out" "out-of-scope .claude/settings.json"
rm -f "$r/.claude/settings.json"

git -C "$r" rm -q billing/README.md
check --source CLAUDE.md --destination .claude/rules/tests.md --index CLAUDE.md
assert_eq "an out-of-scope staged deletion fails" "1" "$rc"
assert_contains "the deleted path is named" "$out" "out-of-scope billing/README.md"
git -C "$r" reset -q -- billing/README.md
git -C "$r" checkout -q -- billing/README.md

git -C "$r" mv src/app.ts src/main.ts
check --source CLAUDE.md --destination .claude/rules/tests.md --index CLAUDE.md
assert_eq "an out-of-scope rename fails" "1" "$rc"
assert_contains "the rename's origin is named" "$out" "out-of-scope src/app.ts"
assert_contains "the rename's target is named" "$out" "out-of-scope src/main.ts"
git -C "$r" mv src/main.ts src/app.ts

r="$(new_repo)" || exit 2
printf '# Billing conventions\n' >"$r/billing/AGENTS.md"
printf '@AGENTS.md\n' >"$r/billing/CLAUDE.md"
printf '# Project\n' >"$r/CLAUDE.md"
check --source CLAUDE.md --destination billing/AGENTS.md --index CLAUDE.md --shim billing/CLAUDE.md
assert_eq "a nested AGENTS.md move with its shim passes" "0" "$rc"
check --source CLAUDE.md --destination billing/AGENTS.md --index CLAUDE.md
assert_eq "an undeclared shim fails" "1" "$rc"
assert_contains "the undeclared shim is named" "$out" "out-of-scope billing/CLAUDE.md"

r="$(new_repo)" || exit 2
printf 'earlier finding\n' >>"$r/src/app.ts"
before="$TMP/before.tsv"
bash "$SCRIPT" snapshot --root "$r" >"$before"
assert_eq "snapshot exits 0" "0" "$?"
mkdir -p "$r/.claude/rules"
printf 'rule\n' >"$r/.claude/rules/tests.md"
printf '# Project\n' >"$r/CLAUDE.md"
check --before "$before" --source CLAUDE.md --destination .claude/rules/tests.md
assert_eq "a change present in the snapshot is not this move's" "0" "$rc"
printf 'more\n' >>"$r/src/app.ts"
check --before "$before" --source CLAUDE.md --destination .claude/rules/tests.md
assert_eq "a further edit to a snapshotted path fails" "1" "$rc"
assert_contains "the re-edited path is named" "$out" "out-of-scope src/app.ts"
git -C "$r" checkout -q -- src/app.ts
check --before "$before" --source CLAUDE.md --destination .claude/rules/tests.md
assert_eq "reverting a snapshotted change fails" "1" "$rc"

r="$(new_repo)" || exit 2
check --source ../outside.md --destination x.md
assert_eq "a declared path outside the root is a usage error" "2" "$rc"
check --source /etc/passwd --destination x.md
assert_eq "an absolute declared path is a usage error" "2" "$rc"
check --destination x.md
assert_eq "a missing --source is a usage error" "2" "$rc"
out="$(bash "$SCRIPT" check --root "$TMP" --source a.md 2>&1)"
rc=$?
assert_eq "a root outside any checkout fails closed" "2" "$rc"
check --before "$TMP/nope.tsv" --source CLAUDE.md
assert_eq "an unreadable snapshot fails closed" "2" "$rc"

printf '\n%d case(s), %d failure(s)\n' "$CASE_NUM" "$FAILED"
[[ $FAILED -eq 0 ]] || exit 1
exit 0
