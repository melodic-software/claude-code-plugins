#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/audit-spine.sh"

# shellcheck source=../../../scripts/test-helpers.sh
source "$SCRIPT_DIR/../../../scripts/test-helpers.sh"

assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "expected to contain: $3 in: $2" ;;
  esac
}

rc=0
OUT=$(bash "$SCRIPT" --help) || rc=$?
assert_eq "--help exits 0" 0 "$rc"
assert_contains "--help prints usage" "$OUT" "Usage:"

REPO="$TEST_TMPDIR/repo"
make_repo "$REPO"
mkdir -p "$REPO/.claude/rules" "$REPO/sub"
printf '@AGENTS.md\n' >"$REPO/CLAUDE.md"
printf '# Root\n\nline a\nline b\n' >"$REPO/AGENTS.md"
printf '# Anonymous\n\nbody\n' >"$REPO/.claude/rules/anonymous.md"
printf -- '---\npaths:\n  - "**/*.py"\n---\n# Scoped\n' >"$REPO/.claude/rules/scoped.md"
printf 'nested\n' >"$REPO/sub/AGENTS.md"
(cd "$REPO" && git add -A && git commit -q -m fixture)

rc=0
OUT=$(cd "$REPO" && bash "$SCRIPT") || rc=$?
assert_eq "spine exits 0 with findings present" 0 "$rc"
assert_contains "header: rules split into always-loaded and path-scoped" "$OUT" "Rules files: 2 (always-loaded: 1, path-scoped: 1)"
assert_contains "header: root file named" "$OUT" "Project root file: CLAUDE.md"
assert_contains "header: root count is import-expanded (1 + 3)" "$OUT" "Root file loaded lines, @imports expanded (200 target): 4"
assert_contains "header: N1 count" "$OUT" "Nested AGENTS.md unwired (N1): 1"
assert_contains "header: RD1 count" "$OUT" "Orphan always-loaded rules (RD1): 1"
assert_contains "header: M2 count" "$OUT" "MEMORY.md index issues (M2): 0"
assert_contains "findings: N1 line folded in" "$OUT" "FAIL [N1]: sub/AGENTS.md"
assert_contains "findings: RD1 line folded in" "$OUT" "WARN [RD1]: .claude/rules/anonymous.md"

OUT=$(cd "$REPO" && bash "$SCRIPT" --summary)
assert_contains "--summary keeps the header" "$OUT" "Nested AGENTS.md unwired (N1): 1"
assert_not_contains "--summary omits the findings block" "$OUT" "Findings:"

printf '@AGENTS.md\n' >"$REPO/sub/CLAUDE.md"
printf -- '---\ndescription: named\n---\n# Named\n\nbody\n' >"$REPO/.claude/rules/anonymous.md"
(cd "$REPO" && git add -A && git commit -q -m clean)
OUT=$(cd "$REPO" && bash "$SCRIPT")
assert_contains "clean spine reports no findings" "$OUT" "none from the deterministic spine"
assert_contains "clean N1 count" "$OUT" "Nested AGENTS.md unwired (N1): 0"

AG="$TEST_TMPDIR/agents-repo"
make_repo "$AG"
printf '# Root\n\nline a\nline b\n' >"$AG/AGENTS.md"
(cd "$AG" && git add -A && git commit -q -m fixture)
OUT=$(cd "$AG" && bash "$SCRIPT" --summary)
assert_contains "header names the natively read AGENTS.md" "$OUT" "Project root file: AGENTS.md"
assert_contains "header counts its lines" "$OUT" "Root file loaded lines, @imports expanded (200 target): 3"

DOTAG="$TEST_TMPDIR/dot-agents-repo"
make_repo "$DOTAG"
mkdir -p "$DOTAG/.claude"
printf '# Root\n\nline a\n' >"$DOTAG/.claude/AGENTS.md"
(cd "$DOTAG" && git add -A && git commit -q -m fixture)
OUT=$(cd "$DOTAG" && bash "$SCRIPT" --summary)
assert_contains "header names a lone .claude/AGENTS.md" "$OUT" "Project root file: .claude/AGENTS.md"

OUT=$(cd "$TEST_TMPDIR" && bash "$SCRIPT" --root "$AG" --summary)
assert_contains "--root audits the named directory from elsewhere" "$OUT" "Project root file: AGENTS.md"
OUT=$(cd "$TEST_TMPDIR" && bash "$SCRIPT" --summary --root "$DOTAG")
assert_contains "--root works after --summary" "$OUT" "Project root file: .claude/AGENTS.md"

rc=0
bash "$SCRIPT" --root "$TEST_TMPDIR/missing" >/dev/null 2>&1 || rc=$?
assert_eq "--root on a missing directory exits 2" 2 "$rc"
rc=0
bash "$SCRIPT" --root >/dev/null 2>&1 || rc=$?
assert_eq "--root without a value exits 2" 2 "$rc"
rc=0
bash "$SCRIPT" --bogus >/dev/null 2>&1 || rc=$?
assert_eq "unknown argument exits 2" 2 "$rc"

report_and_exit
