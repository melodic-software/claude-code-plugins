#!/usr/bin/env bash
# test-scope: docs/contracts/candidate-handoff/candidate-handoff.schema.json
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/nested-agents-check.sh"

# shellcheck source=plugins/harness-memory/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "expected to contain: $3 in: $2" ;;
  esac
}

make_repo() {
  unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_COMMON_DIR GIT_CONFIG
  mkdir -p "$1"
  (
    cd "$1" && git init -q &&
      git config user.email "test@example.com" &&
      git config user.name "test" &&
      git config commit.gpgsign false &&
      git config tag.gpgsign false &&
      git config core.hooksPath /dev/null &&
      git commit -q --allow-empty -m init
  ) || {
    printf 'FAIL: fixture repo setup failed: %s\n' "$1" >&2
    exit 1
  }
}

commit_all() {
  (cd "$1" && git add -A && git commit -q -m "${2:-fixture}") || {
    printf 'FAIL: fixture commit failed in %s\n' "$1" >&2
    exit 1
  }
}

rc=0
OUT=$(bash "$SCRIPT" --help) || rc=$?
assert_eq "--help exits 0" 0 "$rc"
assert_contains "--help prints usage" "$OUT" "Usage:"
rc=0
bash "$SCRIPT" --bogus >/dev/null 2>&1 || rc=$?
assert_eq "a bad argument exits 2" 2 "$rc"
NOREPO="$TEST_TMPDIR/norepo"
mkdir -p "$NOREPO"
rc=0
(cd "$NOREPO" && GIT_CEILING_DIRECTORIES="$TEST_TMPDIR" bash "$SCRIPT") >/dev/null 2>&1 || rc=$?
assert_eq "outside a git repo exits 1" 1 "$rc"

REPO="$TEST_TMPDIR/repo"
make_repo "$REPO"
mkdir -p "$REPO/shimmed" "$REPO/bare" "$REPO/linked" "$REPO/localonly" "$REPO/deep/a/b" "$REPO/vendor/x" "$REPO/node_modules/y"
printf 'root agents\n' >"$REPO/AGENTS.md"
printf '@AGENTS.md\n' >"$REPO/CLAUDE.md"
printf 'shimmed\n' >"$REPO/shimmed/AGENTS.md"
printf '@AGENTS.md\n' >"$REPO/shimmed/CLAUDE.md"
printf 'bare\n' >"$REPO/bare/AGENTS.md"
printf 'linked\n' >"$REPO/linked/AGENTS.md"
MSYS=winsymlinks:nativestrict ln -s AGENTS.md "$REPO/linked/CLAUDE.md"
printf 'localonly\n' >"$REPO/localonly/AGENTS.md"
printf '@AGENTS.md\n' >"$REPO/localonly/CLAUDE.local.md"
printf 'CLAUDE.local.md\n' >"$REPO/.gitignore"
printf 'deep\n' >"$REPO/deep/a/b/AGENTS.md"
printf '# Notes\n\nSee @hub.md for the rest.\n' >"$REPO/deep/a/b/CLAUDE.md"
printf '@AGENTS.md\n' >"$REPO/deep/a/b/hub.md"
printf 'vendored\n' >"$REPO/vendor/x/AGENTS.md"
printf 'module\n' >"$REPO/node_modules/y/AGENTS.md"
commit_all "$REPO"

rc=0
OUT=$(cd "$REPO" && bash "$SCRIPT") || rc=$?
assert_eq "report exits 0 (advisory)" 0 "$rc"
assert_contains "flags the bare nested AGENTS.md" "$OUT" "FAIL [N1]: bare/AGENTS.md"
assert_not_contains "an @AGENTS.md shim wires it" "$OUT" "shimmed/AGENTS.md"
assert_not_contains "a symlinked CLAUDE.md wires it" "$OUT" "linked/AGENTS.md"
assert_not_contains "a gitignored CLAUDE.local.md shim wires it" "$OUT" "localonly/AGENTS.md"
assert_not_contains "a one-hop import chain wires it" "$OUT" "deep/a/b/AGENTS.md"
assert_not_contains "a vendored tree is not examined" "$OUT" "vendor/x/AGENTS.md"
assert_not_contains "node_modules is not examined" "$OUT" "node_modules/y/AGENTS.md"
assert_not_contains "the root AGENTS.md is not examined" "$OUT" "FAIL [N1]: AGENTS.md"

OUT=$(cd "$REPO" && bash "$SCRIPT" --count)
assert_eq "--count == 1" "1" "$OUT"
rc=0
(cd "$REPO" && bash "$SCRIPT" --check) >/dev/null 2>&1 || rc=$?
assert_eq "--check exits 1 with a finding" 1 "$rc"

printf '# Bare\n\nNo import here.\n' >"$REPO/bare/CLAUDE.md"
commit_all "$REPO" "sibling without import"
OUT=$(cd "$REPO" && bash "$SCRIPT" --count)
assert_eq "a sibling CLAUDE.md with no import does not wire it" "1" "$OUT"

printf '@AGENTS.md\n' >"$REPO/bare/CLAUDE.md"
commit_all "$REPO" "add shim"
OUT=$(cd "$REPO" && bash "$SCRIPT")
assert_contains "clean repo reports none" "$OUT" "No unwired nested AGENTS.md"
rc=0
(cd "$REPO" && bash "$SCRIPT" --check) >/dev/null 2>&1 || rc=$?
assert_eq "--check exits 0 when clean" 0 "$rc"

mkdir -p "$REPO/untracked"
printf 'untracked\n' >"$REPO/untracked/AGENTS.md"
OUT=$(cd "$REPO" && bash "$SCRIPT" --count)
assert_eq "untracked files are outside discovery" "0" "$OUT"

ENTRY="$TEST_TMPDIR/entry"
make_repo "$ENTRY"
mkdir -p "$ENTRY/.claude" "$ENTRY/byroot" "$ENTRY/bydotclaude" "$ENTRY/anc/mid/leaf" "$ENTRY/still-bare"
printf '# Root\n@byroot/AGENTS.md\n' >"$ENTRY/CLAUDE.md"
printf '@../bydotclaude/AGENTS.md\n' >"$ENTRY/.claude/CLAUDE.md"
printf 'byroot\n' >"$ENTRY/byroot/AGENTS.md"
printf 'bydotclaude\n' >"$ENTRY/bydotclaude/AGENTS.md"
printf '# Ancestor\n@mid/leaf/AGENTS.md\n' >"$ENTRY/anc/CLAUDE.md"
printf 'leaf\n' >"$ENTRY/anc/mid/leaf/AGENTS.md"
printf 'still bare\n' >"$ENTRY/still-bare/AGENTS.md"
commit_all "$ENTRY"

OUT=$(cd "$ENTRY" && bash "$SCRIPT")
assert_not_contains "an import from the root CLAUDE.md wires it" "$OUT" "byroot/AGENTS.md"
assert_not_contains "an import from the root .claude/CLAUDE.md wires it" "$OUT" "bydotclaude/AGENTS.md"
assert_not_contains "an import from an ancestor CLAUDE.md wires it" "$OUT" "anc/mid/leaf/AGENTS.md"
assert_contains "a file no entry point imports is still a finding" "$OUT" "FAIL [N1]: still-bare/AGENTS.md"
OUT=$(cd "$ENTRY" && bash "$SCRIPT" --count)
assert_eq "--count == 1 with three entry-point-wired files" "1" "$OUT"

HOPS="$TEST_TMPDIR/hops"
make_repo "$HOPS"
mkdir -p "$HOPS/four" "$HOPS/five"
printf '@h1.md\n' >"$HOPS/four/CLAUDE.md"
printf '@h2.md\n' >"$HOPS/four/h1.md"
printf '@h3.md\n' >"$HOPS/four/h2.md"
printf '@AGENTS.md\n' >"$HOPS/four/h3.md"
printf 'four\n' >"$HOPS/four/AGENTS.md"
printf '@h1.md\n' >"$HOPS/five/CLAUDE.md"
printf '@h2.md\n' >"$HOPS/five/h1.md"
printf '@h3.md\n' >"$HOPS/five/h2.md"
printf '@h4.md\n' >"$HOPS/five/h3.md"
printf '@AGENTS.md\n' >"$HOPS/five/h4.md"
printf 'five\n' >"$HOPS/five/AGENTS.md"
commit_all "$HOPS"

OUT=$(cd "$HOPS" && bash "$SCRIPT")
assert_not_contains "a fourth-hop AGENTS.md is wired" "$OUT" "four/AGENTS.md"
assert_contains "a fifth-hop AGENTS.md is not loaded, so it is a finding" "$OUT" "FAIL [N1]: five/AGENTS.md"

NATIVE="$TEST_TMPDIR/native"
make_repo "$NATIVE"
mkdir -p "$NATIVE/bare" "$NATIVE/ownclaude"
printf 'root agents\n' >"$NATIVE/AGENTS.md"
printf 'bare\n' >"$NATIVE/bare/AGENTS.md"
printf 'own\n' >"$NATIVE/ownclaude/AGENTS.md"
printf '# Directory notes, no import\n' >"$NATIVE/ownclaude/CLAUDE.md"
commit_all "$NATIVE"

OUT=$(cd "$NATIVE" && bash "$SCRIPT")
assert_not_contains "a bare nested AGENTS.md with no CLAUDE.md above it is not a finding" "$OUT" "bare/AGENTS.md"
assert_contains "a non-importing CLAUDE.md in its own directory still blocks it" "$OUT" "FAIL [N1]: ownclaude/AGENTS.md"
OUT=$(cd "$NATIVE" && bash "$SCRIPT" --count)
assert_eq "--count counts only the blocked one" "1" "$OUT"

printf '@AGENTS.md\n' >"$NATIVE/ownclaude/CLAUDE.md"
commit_all "$NATIVE" "shim the blocked one"
rc=0
(cd "$NATIVE" && bash "$SCRIPT" --check) >/dev/null 2>&1 || rc=$?
assert_eq "--check exits 0 when only unblocked files remain" 0 "$rc"

DOTC="$TEST_TMPDIR/dotclaude"
make_repo "$DOTC"
mkdir -p "$DOTC/blocked/.claude" "$DOTC/wired/.claude" "$DOTC/free"
printf 'root agents\n' >"$DOTC/AGENTS.md"
printf 'blocked\n' >"$DOTC/blocked/AGENTS.md"
printf '# Notes, no import\n' >"$DOTC/blocked/.claude/CLAUDE.md"
printf 'wired\n' >"$DOTC/wired/AGENTS.md"
printf '@../AGENTS.md\n' >"$DOTC/wired/.claude/CLAUDE.md"
printf 'free\n' >"$DOTC/free/AGENTS.md"
commit_all "$DOTC"

OUT=$(cd "$DOTC" && bash "$SCRIPT")
assert_contains "a nested .claude/CLAUDE.md with no import is a finding" "$OUT" "FAIL [N1]: blocked/AGENTS.md"
assert_not_contains "a nested .claude/CLAUDE.md that imports it wires it" "$OUT" "wired/AGENTS.md"
assert_not_contains "a directory with none of the three is not a finding" "$OUT" "free/AGENTS.md"

OWNED="$TEST_TMPDIR/owned"
make_repo "$OWNED"
mkdir -p "$OWNED/.cursor" "$OWNED/.github"
printf '@AGENTS.md\n' >"$OWNED/CLAUDE.md"
printf 'root agents\n' >"$OWNED/AGENTS.md"
printf 'cursor\n' >"$OWNED/.cursor/AGENTS.md"
printf '# Cursor-dir notes for Claude, no import\n' >"$OWNED/.cursor/CLAUDE.md"
printf '# Workflow notes for Claude\n' >"$OWNED/.github/CLAUDE.md"
commit_all "$OWNED"

OUT=$(cd "$OWNED" && bash "$SCRIPT")
assert_not_contains "another tool's AGENTS.md is never a finding" "$OUT" ".cursor/AGENTS.md"
OUT=$(cd "$OWNED" && bash "$SCRIPT" --count)
assert_eq "and a Claude CLAUDE.md there is not an AGENTS.md finding either" "0" "$OUT"

CHEZ="$TEST_TMPDIR/chezmoi"
make_repo "$CHEZ"
printf '# Root, no import\n' >"$CHEZ/CLAUDE.md"
for d in dot_gemini/extensions/rules dot_claude/x dot_codex/x dot_cursor/x private_dot_claude/x .gemini/x src/dot_geminix; do
  mkdir -p "$CHEZ/$d"
  printf 'nested\n' >"$CHEZ/$d/AGENTS.md"
done
commit_all "$CHEZ"

OUT=$(cd "$CHEZ" && bash "$SCRIPT")
assert_not_contains "a chezmoi dot_gemini source is not examined" "$OUT" "dot_gemini/extensions/rules/AGENTS.md"
assert_not_contains "a chezmoi dot_claude source is not examined" "$OUT" "dot_claude/x/AGENTS.md"
assert_not_contains "a chezmoi dot_codex source is not examined" "$OUT" "dot_codex/x/AGENTS.md"
assert_not_contains "a chezmoi dot_cursor source is not examined" "$OUT" "dot_cursor/x/AGENTS.md"
assert_not_contains "a chezmoi attribute-prefixed source is not examined" "$OUT" "private_dot_claude/x/AGENTS.md"
assert_not_contains "the .gemini tree is not examined" "$OUT" ".gemini/x/AGENTS.md"
assert_contains "only an exact chezmoi source segment is excluded" "$OUT" "FAIL [N1]: src/dot_geminix/AGENTS.md"
OUT=$(cd "$CHEZ" && bash "$SCRIPT" --count)
assert_eq "--count excludes the chezmoi tool-source trees" "1" "$OUT"

NONE="$TEST_TMPDIR/none"
make_repo "$NONE"
printf '# Root\n' >"$NONE/CLAUDE.md"
commit_all "$NONE"
OUT=$(cd "$NONE" && bash "$SCRIPT" --count)
assert_eq "no nested AGENTS.md => 0" "0" "$OUT"

FIX="$TEST_TMPDIR/fixtures"
make_repo "$FIX"
for d in pkg/tests/fixtures/case evals/case src/__fixtures__/case go/testdata/case src/real my-fixtures; do
  mkdir -p "$FIX/$d"
  printf 'nested\n' >"$FIX/$d/AGENTS.md"
  printf '# Notes, no import\n' >"$FIX/$d/CLAUDE.md"
done
commit_all "$FIX"

OUT=$(cd "$FIX" && bash "$SCRIPT")
assert_not_contains "a tests/fixtures AGENTS.md is not examined" "$OUT" "pkg/tests/fixtures/case/AGENTS.md"
assert_not_contains "an evals AGENTS.md is not examined" "$OUT" "evals/case/AGENTS.md"
assert_not_contains "a __fixtures__ AGENTS.md is not examined" "$OUT" "src/__fixtures__/case/AGENTS.md"
assert_not_contains "a testdata AGENTS.md is not examined" "$OUT" "go/testdata/case/AGENTS.md"
assert_contains "a production-tree AGENTS.md is still flagged" "$OUT" "FAIL [N1]: src/real/AGENTS.md"
assert_contains "only an exact fixtures segment is excluded" "$OUT" "FAIL [N1]: my-fixtures/AGENTS.md"
OUT=$(cd "$FIX" && bash "$SCRIPT" --count)
assert_eq "--count excludes the fixture trees" "2" "$OUT"

rc=0
OUT=$(cd "$TEST_TMPDIR" && bash "$SCRIPT" --repo "$FIX" --json --unattended) || rc=$?
assert_eq "--repo --json --unattended exits 0" 0 "$rc"
assert_handoff_valid "--json prints a valid candidate-handoff/v1 envelope" "$OUT"
assert_eq "--json lists one candidate per finding" "2" "$(jq '.candidates | length' <<<"$OUT")"
assert_eq "--json status is ok" "ok" "$(jq -r '.status' <<<"$OUT")"
assert_eq "--json names the read root" "$(cd "$FIX" && pwd -P)" "$(jq -r '.repo' <<<"$OUT")"
assert_eq "--json ids are stable and path-derived" "nested-agents-unwired:my-fixtures/AGENTS.md nested-agents-unwired:src/real/AGENTS.md" \
  "$(jq -r '[.candidates[].id] | join(" ")' <<<"$OUT")"
assert_eq "--json locations are repo-relative" "src/real/AGENTS.md" "$(jq -r '.candidates[1].locations[0].path' <<<"$OUT")"
assert_eq "--json names the producer script" "skills/audit/scripts/nested-agents-check.sh" "$(jq -r '.producer.script' <<<"$OUT")"
OUT=$(cd "$NONE" && bash "$SCRIPT" --json)
assert_handoff_valid "--json on a clean repo is valid" "$OUT"
assert_eq "--json on a clean repo has no candidates" "0" "$(jq '.candidates | length' <<<"$OUT")"

rc=0
OUT=$(GIT_CEILING_DIRECTORIES="$TEST_TMPDIR" bash "$SCRIPT" --repo "$NOREPO" --json --unattended) || rc=$?
assert_eq "--json outside a git repo still exits 0" 0 "$rc"
assert_handoff_valid "--json outside a git repo is a valid gap envelope" "$OUT"
assert_eq "--json outside a git repo reports status gap" "gap not-a-repository" "$(jq -r '"\(.status) \(.gaps[0].code)"' <<<"$OUT")"

CORRUPT="$TEST_TMPDIR/corrupt-index"
make_repo "$CORRUPT"
printf 'not an index\n' >"$CORRUPT/.git/index"
rc=0
OUT=$(bash "$SCRIPT" --repo "$CORRUPT" --json --unattended) || rc=$?
assert_eq "--json with an unreadable index still exits 0" 0 "$rc"
assert_handoff_valid "--json with an unreadable index is a valid gap envelope" "$OUT"
assert_eq "--json with an unreadable index reports status gap" "gap index-unreadable 0" \
  "$(jq -r '"\(.status) \(.gaps[0].code) \(.candidates | length)"' <<<"$OUT")"
rc=0
bash "$SCRIPT" --repo "$CORRUPT" >/dev/null 2>&1 || rc=$?
assert_eq "an unreadable index exits 1 rather than reporting clean" 1 "$rc"
rc=0
bash "$SCRIPT" --repo "$CORRUPT" --count >/dev/null 2>&1 || rc=$?
assert_eq "--count with an unreadable index exits 1" 1 "$rc"
rc=0
bash "$SCRIPT" --repo "$TEST_TMPDIR/missing" --json >/dev/null 2>&1 || rc=$?
assert_eq "--repo on a missing directory exits 2" 2 "$rc"
rc=0
bash "$SCRIPT" --repo >/dev/null 2>&1 || rc=$?
assert_eq "--repo without a value exits 2" 2 "$rc"
rc=0
bash "$SCRIPT" --json --count >/dev/null 2>&1 || rc=$?
assert_eq "--json with --count exits 2" 2 "$rc"

report_and_exit
