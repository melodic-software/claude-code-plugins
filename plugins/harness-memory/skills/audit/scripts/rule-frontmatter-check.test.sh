#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/rule-frontmatter-check.sh"

# shellcheck source=plugins/harness-memory/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

rc=0
OUT=$(bash "$SCRIPT" --help) || rc=$?
assert_exit "--help exits 0" 0 "$rc"
assert_contains "--help prints usage" "$OUT" "Usage:"

REPO="$TEST_TMPDIR/repo"
make_repo "$REPO"
mkdir -p "$REPO/.claude/rules/nested"
for key in globs applyTo alwaysApply path; do
  printf -- '---\ndescription: Scoped by %s\n%s: "src/**/*.ts"\n---\n\n# Rule\n' "$key" "$key" >"$REPO/.claude/rules/$key.md"
done
printf -- '---\npaths: **/*.ts\n---\n\n# Broken\n' >"$REPO/.claude/rules/nested/broken.md"
printf -- '---\ndescription: TypeScript rules\npaths:\n  - "src/**/*.ts"\n---\n\n# Scoped\n' >"$REPO/.claude/rules/scoped.md"
printf -- '---\npaths:\n  - "src/**/*.ts"\nglobs: "src/**/*.ts"\n---\n\n# Both\n' >"$REPO/.claude/rules/both.md"
printf '# No front matter\n' >"$REPO/.claude/rules/plain.md"
(cd "$REPO" && git add -A && git commit -q -m "fixture")
before="$(cd "$REPO" && git status --porcelain && git rev-parse HEAD:.claude/rules)"

rc=0
OUT=$(cd "$REPO" && bash "$SCRIPT") || rc=$?
assert_exit "report exits 0 (advisory)" 0 "$rc"
for key in globs applyTo alwaysApply path; do
  assert_contains "RF1 names the $key rule, line and key" "$OUT" \
    "FAIL [RF1]: .claude/rules/$key.md:3 scopes with $key:, which Claude Code ignores"
done
assert_contains "RF2 names the unparsable rule below a subdirectory" "$OUT" \
  "FAIL [RF2]: .claude/rules/nested/broken.md:2 front matter does not parse (plain value starts with * (an undefined YAML alias)"
assert_not_contains "a rule scoped by paths with a description is clean" "$OUT" "scoped.md"
assert_not_contains "an ignored key beside paths is not a finding" "$OUT" "both.md"
assert_not_contains "a rule with no front matter is not a finding" "$OUT" "plain.md"
assert_contains "a local finding carries the local route" "$OUT" "local: scope it with a paths: list"

OUT=$(cd "$REPO" && bash "$SCRIPT" --count)
assert_eq "--count == 5" "5" "$OUT"

after="$(cd "$REPO" && git status --porcelain && git rev-parse HEAD:.claude/rules)"
assert_eq "the check rewrites no rule" "$before" "$after"

OUT=$(cd "$REPO/.claude" && bash "$SCRIPT" --count)
assert_eq "runs from the repository root wherever it starts" "5" "$OUT"

CLEAN="$TEST_TMPDIR/clean"
make_repo "$CLEAN"
mkdir -p "$CLEAN/.claude/rules"
printf -- '---\ndescription: Prose style\n---\n\n# Prose\n' >"$CLEAN/.claude/rules/prose.md"
(cd "$CLEAN" && git add -A && git commit -q -m "clean")
OUT=$(cd "$CLEAN" && bash "$SCRIPT")
assert_contains "a clean repository says so" "$OUT" "No rule front matter"

CRLF="$TEST_TMPDIR/crlf"
make_repo "$CRLF"
mkdir -p "$CRLF/.claude/rules"
printf -- '---\r\nglobs: "**/*.ts"\r\n---\r\n' >"$CRLF/.claude/rules/crlf.md"
OUT=$(cd "$CRLF" && bash "$SCRIPT")
assert_contains "a rule with CRLF line endings is screened" "$OUT" "FAIL [RF1]: .claude/rules/crlf.md:2 scopes with globs:"

SYNC="$TEST_TMPDIR/synced"
make_repo "$SYNC"
mkdir -p "$SYNC/.claude/rules"
printf -- '---\napplyTo: "**/*.md"\n---\n\n# Synced\n' >"$SYNC/.claude/rules/synced.md"
(cd "$SYNC" && git add -A && git commit -q -m "chore: sync standards components (#7)")
OUT=$(cd "$SYNC" && bash "$SCRIPT")
assert_contains "a synced finding carries the upstream route" "$OUT" "synced (commit, upstream: unknown): fix at the sync's source"

report_and_exit
