#!/usr/bin/env bash
# test-scope: docs/contracts/candidate-handoff/candidate-handoff.schema.json
# test-scope: plugins/harness-memory/skills/audit/scripts/*  # the spy fixture copies the whole scripts dir
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/audit-spine.sh"

# shellcheck source=plugins/harness-memory/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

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

OUT=$(cd "$REPO/sub" && bash "$SCRIPT")
assert_contains "header from a subdirectory reads the repository's rules" "$OUT" "Rules files: 2 (always-loaded: 1, path-scoped: 1)"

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
rc=0
bash "$SCRIPT" --repo "$TEST_TMPDIR/missing" --json >/dev/null 2>&1 || rc=$?
assert_eq "--repo on a missing directory exits 2" 2 "$rc"

FIND="$TEST_TMPDIR/findings-repo"
make_repo "$FIND"
mkdir -p "$FIND/.claude/rules" "$FIND/sub" "$FIND/tests/fixtures/x"
printf '@AGENTS.md\n' >"$FIND/CLAUDE.md"
printf '# Root\n' >"$FIND/AGENTS.md"
printf '# Anonymous\n\nbody\n' >"$FIND/.claude/rules/anonymous.md"
printf -- '---\ndescription: d\nglobs: "**/*.md"\n---\n# Globs\n' >"$FIND/.claude/rules/globs.md"
printf -- '---\ndescription: d\npaths: **/*.md\n---\n# Broken\n' >"$FIND/.claude/rules/broken.md"
printf 'nested\n' >"$FIND/sub/AGENTS.md"
printf '# Notes, no import\n' >"$FIND/sub/CLAUDE.md"
printf 'fixture\n' >"$FIND/tests/fixtures/x/AGENTS.md"
printf '# Notes, no import\n' >"$FIND/tests/fixtures/x/CLAUDE.md"
(cd "$FIND" && git add -A && git commit -q -m fixture)
CFG="$TEST_TMPDIR/cfg"
mkdir -p "$CFG/projects/proj/memory"
printf -- '- [Gone](gone.md)\n' >"$CFG/projects/proj/memory/MEMORY.md"
printf 'topic\n' >"$CFG/projects/proj/memory/topic.md"

SPY="$TEST_TMPDIR/spy"
cp -R "$SCRIPT_DIR" "$SPY"
for s in memory-dir-stats.sh instruction-load-stats.sh nested-agents-check.sh orphan-rule-check.sh memory-index-refs-check.sh rule-frontmatter-check.sh; do
  mv "$SPY/$s" "$SPY/${s%.sh}.real.sh"
  cat >"$SPY/$s" <<EOF
#!/usr/bin/env bash
printf '%s\n' "$s \$*" >>"\$SPY_LOG"
exec bash "$SPY/${s%.sh}.real.sh" "\$@"
EOF
done
export SPY_LOG="$TEST_TMPDIR/spy.log"
: >"$SPY_LOG"
OUT=$(cd "$FIND" && bash "$SPY/audit-spine.sh")
for s in nested-agents-check.sh orphan-rule-check.sh memory-index-refs-check.sh rule-frontmatter-check.sh; do
  assert_eq "$s runs exactly once per pass" "1" "$(grep -c "^$s" "$SPY_LOG")"
done
assert_contains "deduplicated header still counts N1" "$OUT" "Nested AGENTS.md unwired (N1): 1"
assert_contains "deduplicated header still counts RD1" "$OUT" "Orphan always-loaded rules (RD1): 1"
assert_contains "deduplicated findings still list N1" "$OUT" "FAIL [N1]: sub/AGENTS.md"
assert_contains "header counts RF1 and RF2" "$OUT" "Rule front matter Claude Code ignores (RF1, RF2): 2"
assert_contains "findings: RF1 line folded in" "$OUT" "FAIL [RF1]: .claude/rules/globs.md:3 scopes with globs:"
assert_contains "findings: RF2 line folded in" "$OUT" "FAIL [RF2]: .claude/rules/broken.md:3 front matter does not parse"
assert_not_contains "a fixture AGENTS.md is not a spine finding" "$OUT" "tests/fixtures/x/AGENTS.md"

: >"$SPY_LOG"
rc=0
OUT=$(cd "$TEST_TMPDIR" && CLAUDE_CONFIG_DIR="$CFG" CLAUDE_CODE_PROJECT_DIR_NAME=proj bash "$SPY/audit-spine.sh" --repo "$FIND" --json --unattended) || rc=$?
assert_eq "--repo --json --unattended exits 0" 0 "$rc"
assert_handoff_valid "--json prints a valid candidate-handoff/v1 envelope" "$OUT"
for s in nested-agents-check.sh orphan-rule-check.sh memory-index-refs-check.sh rule-frontmatter-check.sh; do
  assert_eq "$s runs exactly once under --json" "1" "$(grep -c "^$s" "$SPY_LOG")"
done
assert_eq "--json status is ok" "ok" "$(jq -r '.status' <<<"$OUT")"
assert_eq "--json names the read root" "$(cd "$FIND" && pwd -P)" "$(jq -r '.repo' <<<"$OUT")"
assert_eq "--json folds N1, RD1, both M2 kinds and both RF kinds in" \
  "nested-agents-unwired:sub/AGENTS.md orphan-rule:.claude/rules/anonymous.md memory-index-missing:gone.md memory-index-orphan:topic.md rule-frontmatter-unparsable:.claude/rules/broken.md rule-ignored-key:.claude/rules/globs.md:globs" \
  "$(jq -r '[.candidates[].id] | join(" ")' <<<"$OUT")"
assert_eq "--json memory-dir candidates point at the whole repository" "." "$(jq -r '.candidates[2].locations[0].path' <<<"$OUT")"
assert_eq "--json gates the RD1, M2 and RF candidates" "false true true true true true" "$(jq -r '[.candidates[].human_gated | tostring] | join(" ")' <<<"$OUT")"
assert_eq "--json producer is the audit skill" "harness-memory audit skills/audit/scripts/audit-spine.sh" \
  "$(jq -r '"\(.producer.plugin) \(.producer.skill) \(.producer.script)"' <<<"$OUT")"

NOREPO="$TEST_TMPDIR/norepo"
mkdir -p "$NOREPO"
rc=0
OUT=$(GIT_CEILING_DIRECTORIES="$TEST_TMPDIR" CLAUDE_CONFIG_DIR="$CFG" CLAUDE_CODE_PROJECT_DIR_NAME=empty bash "$SCRIPT" --repo "$NOREPO" --json --unattended) || rc=$?
assert_eq "--json outside a git repo still exits 0" 0 "$rc"
assert_handoff_valid "--json outside a git repo is a valid envelope" "$OUT"
assert_eq "--json outside a git repo is partial with a gap per git-backed check" "partial 2" "$(jq -r '"\(.status) \(.gaps | length)"' <<<"$OUT")"

CORRUPT="$TEST_TMPDIR/corrupt-index"
make_repo "$CORRUPT"
printf 'not an index\n' >"$CORRUPT/.git/index"
rc=0
OUT=$(CLAUDE_CONFIG_DIR="$CFG" CLAUDE_CODE_PROJECT_DIR_NAME=empty bash "$SCRIPT" --repo "$CORRUPT" --json --unattended) || rc=$?
assert_eq "--json with an unreadable index still exits 0" 0 "$rc"
assert_handoff_valid "--json with an unreadable index is a valid envelope" "$OUT"
assert_eq "--json with an unreadable index reports N1 as a gap, not a clean pass" "partial nested-agents-check.sh" \
  "$(jq -r '"\(.status) \([.gaps[].surface] | map(select(. == "nested-agents-check.sh")) | join(" "))"' <<<"$OUT")"

OUT=$(CLAUDE_CONFIG_DIR="$CFG" CLAUDE_CODE_PROJECT_DIR_NAME=proj bash "$SCRIPT" --repo "$FIND" --summary)
assert_eq "--summary carries every check's count" "1 1 2 2" \
  "$(printf '%s\n' "$OUT" | sed -nE 's/.*\((N1|RD1|M2|RF1, RF2)\): //p' | tr '\n' ' ' | sed 's/ $//')"
OUT=$(GIT_CEILING_DIRECTORIES="$TEST_TMPDIR" CLAUDE_CONFIG_DIR="$CFG" CLAUDE_CODE_PROJECT_DIR_NAME=empty bash "$SCRIPT" --repo "$NOREPO" --summary)
assert_contains "--summary shows a check that cannot run as ?" "$OUT" "Nested AGENTS.md unwired (N1): ?"

DOTCLAUDE="$TEST_TMPDIR/dot-claude-repo"
make_repo "$DOTCLAUDE"
mkdir -p "$DOTCLAUDE/.claude"
printf '# Root\n\nline a\n' >"$DOTCLAUDE/.claude/CLAUDE.md"
printf 'displaced\n' >"$DOTCLAUDE/AGENTS.md"
OUT=$(cd "$DOTCLAUDE" && bash "$SCRIPT" --summary)
assert_contains "header names a lone .claude/CLAUDE.md" "$OUT" "Project root file: .claude/CLAUDE.md"
assert_contains "header counts the .claude/CLAUDE.md lines" "$OUT" "Root file loaded lines, @imports expanded (200 target): 2"

report_and_exit
