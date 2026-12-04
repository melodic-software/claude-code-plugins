#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/detect.sh"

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
  if [[ "$2" == "$3" ]]; then
    pass "$1"
  else
    fail "$1" "exit $2" "exit $3"
  fi
}
assert_contains() {
  case "$2" in
    *"$3"*) pass "$1" ;;
    *) fail "$1" "contains: $3" "$2" ;;
  esac
}
assert_not_contains() {
  case "$2" in
    *"$3"*) fail "$1" "does not contain: $3" "$2" ;;
    *) pass "$1" ;;
  esac
}

FIXTURE_LIST="$(mktemp)"
# shellcheck disable=SC2329  # invoked indirectly via the EXIT trap below
cleanup_fixtures() {
  local d
  while IFS= read -r -d '' d; do
    [[ -n "$d" ]] && rm -rf "$d"
  done <"$FIXTURE_LIST"
  rm -f "$FIXTURE_LIST"
}
trap cleanup_fixtures EXIT

fixture_dir() {
  local d
  d="$(mktemp -d)"
  printf '%s\0' "$d" >>"$FIXTURE_LIST"
  printf '%s' "$d"
}

out="$(bash "$SCRIPT" --help 2>&1)"
code=$?
assert_exit "--help exits 0" 0 "$code"
assert_contains "--help prints usage" "$out" "Usage: detect.sh"

out="$(bash "$SCRIPT" 2>&1)"
code=$?
assert_exit "no args exits 2" 2 "$code"

out="$(bash "$SCRIPT" /nonexistent/definitely-missing.md 2>&1)"
code=$?
assert_exit "missing path exits 2" 2 "$code"

d="$(fixture_dir)"
mkdir -p "$d/.claude/rules" "$d/skill/context"
{
  printf '# Facts\n\n- one\n'
} >"$d/CLAUDE.md"
{
  printf '# Unscoped rule\n\nAlways loaded.\n'
} >"$d/.claude/rules/style.md"
{
  printf -- '---\npaths:\n  - "src/**"\n---\n\n# Scoped rule\n'
} >"$d/.claude/rules/scoped.md"
{
  printf -- '---\ndescription: x\n---\n\n## Hub\n\nSee [context/spec.md](context/spec.md) when parsing specs.\n'
} >"$d/skill/SKILL.md"
{
  printf '# Spec\n\nDetail.\n'
} >"$d/skill/context/spec.md"
{
  printf '# Notes\n\nFloating file.\n'
} >"$d/notes.md"
mkdir -p "$d/packages/api"
{
  printf '# API conventions\n\n- local fact\n'
} >"$d/packages/api/CLAUDE.md"

out="$(bash "$SCRIPT" "$d" 2>&1)"
code=$?
assert_exit "tier scan exits 0" 0 "$code"
assert_contains "root CLAUDE.md is always" "$out" "$d/CLAUDE.md	lines=3	words=4	h2=0	tier=always"
assert_contains "nested subtree CLAUDE.md is invocation" "$(printf '%s\n' "$out" | grep 'packages/api/CLAUDE.md')" "tier=invocation"

out_sf="$( (cd "$d" && bash "$SCRIPT" CLAUDE.md) 2>&1)"
assert_contains "single-file bare CLAUDE.md is always" "$(printf '%s\n' "$out_sf" | grep '^file')" "tier=always"
out_sf="$( (cd "$d" && bash "$SCRIPT" packages/api/CLAUDE.md) 2>&1)"
assert_contains "single-file nested CLAUDE.md is invocation" "$(printf '%s\n' "$out_sf" | grep '^file')" "tier=invocation"
assert_contains "unscoped rule is always" "$out" "style.md"
assert_contains "unscoped rule tier" "$(printf '%s\n' "$out" | grep 'style.md')" "tier=always"
assert_contains "paths-scoped rule is invocation" "$(printf '%s\n' "$out" | grep 'scoped.md')" "tier=invocation"
assert_contains "SKILL.md is invocation" "$(printf '%s\n' "$out" | grep 'SKILL.md	')" "tier=invocation"
assert_contains "context spoke is on-demand" "$(printf '%s\n' "$out" | grep 'spec.md	')" "tier=on-demand"
assert_contains "unplaceable file is unknown" "$(printf '%s\n' "$out" | grep 'notes.md')" "tier=unknown"

assert_contains "pointer emitted with ctx" "$out" "pointer	$d/skill/SKILL.md	7	context/spec.md	resolved=yes"

d2="$(fixture_dir)"
mkdir -p "$d2"
{
  printf '# Hub\n\n[missing](gone.md) and [site](https://example.com/x.md) and [anchor](#local)\n'
} >"$d2/hub.md"
out="$(bash "$SCRIPT" "$d2" 2>&1)"
assert_contains "unresolved pointer flagged" "$out" "gone.md	resolved=no"
assert_not_contains "absolute URL skipped as pointer target" "$out" "	https://example.com/x.md	"
assert_contains "unresolved counted" "$out" "unresolved=1"

d3="$(fixture_dir)"
mkdir -p "$d3/skill/context"
{
  # shellcheck disable=SC2016  # literal backticks belong in the fixture text
  printf -- '---\ndescription: x\n---\n\n## Hub\n\nSee [context/linked.md](context/linked.md) for detail.\n\nAlso see `context/ticked.md` when calibrating.\n'
} >"$d3/skill/SKILL.md"
{
  printf '# Linked\n\nOnward: [deep.md](deep.md)\n'
} >"$d3/skill/context/linked.md"
{
  printf '# Deep\n\nBottom.\n'
} >"$d3/skill/context/deep.md"
{
  printf '# Orphan\n\nUnreferenced.\n'
} >"$d3/skill/context/orphan.md"
{
  printf '# Ticked\n\nReferenced by backtick mention only.\n'
} >"$d3/skill/context/ticked.md"
{
  printf '# Cycle A\n\nSee [cycle-b.md](cycle-b.md).\n'
} >"$d3/skill/context/cycle-a.md"
{
  printf '# Cycle B\n\nSee [cycle-a.md](cycle-a.md).\n'
} >"$d3/skill/context/cycle-b.md"
out="$(bash "$SCRIPT" "$d3" 2>&1)"
assert_contains "orphan spoke detected" "$out" "orphan	$d3/skill/context/orphan.md"
assert_not_contains "linked spoke not orphaned" "$out" "orphan	$d3/skill/context/linked.md"
assert_not_contains "chain-target spoke not orphaned" "$out" "orphan	$d3/skill/context/deep.md"
assert_not_contains "backtick-mentioned spoke not orphaned" "$out" "orphan	$d3/skill/context/ticked.md"
assert_contains "disconnected cycle member A is orphaned" "$out" "orphan	$d3/skill/context/cycle-a.md"
assert_contains "disconnected cycle member B is orphaned" "$out" "orphan	$d3/skill/context/cycle-b.md"
assert_contains "spoke-to-spoke chain detected" "$out" "chain	$d3/skill/context/linked.md	3	deep.md"
assert_contains "summary counts orphans and chains" "$out" "orphans=3	chains=3"

d3b="$(fixture_dir)"
mkdir -p "$d3b/skill/context"
{
  printf -- '---\ndescription: "b"\n---\n\n# Hub\n\n'
  # shellcheck disable=SC2016  # literal backticks are the citation form under test
  printf 'Detail lives in `context/ticked-only.md`, cited in backticks alone.\n'
} >"$d3b/skill/SKILL.md"
printf '# Ticked only\n\nBody.\n' >"$d3b/skill/context/ticked-only.md"
out3b="$(bash "$SCRIPT" "$d3b/skill/SKILL.md")"
assert_not_contains "backtick-only hub does not orphan its spoke" \
  "$out3b" "orphan	$d3b/skill/context/ticked-only.md"
assert_contains "backtick-only hub reports zero orphans" "$out3b" "orphans=0"

d4="$(fixture_dir)"
{
  printf '# Ref\n\n- [a](#a)\n- [b](#b)\n- [c](#c)\n\n## a\n\n## b\n\n## c\n'
} >"$d4/ref.md"
{
  printf '# Ref2\n\n- [a](#a)\n\n## a\n'
} >"$d4/ref2.md"
{
  printf '# Deep anchors\n'
  for i in $(seq 1 45); do printf 'filler line %s\n' "$i"; done
  printf -- '- [a](#a)\n- [b](#b)\n- [c](#c)\n'
} >"$d4/ref3.md"
{
  printf '# Compact\n\nJump: [a](#a) [b](#b) [c](#c)\n\n## a\n\n## b\n\n## c\n'
} >"$d4/ref4.md"
out="$(bash "$SCRIPT" "$d4" 2>&1)"
assert_contains "3+ anchor links near top = toc yes" "$(printf '%s\n' "$out" | grep 'ref.md	')" "toc=yes"
assert_contains "under 3 anchors = toc no" "$(printf '%s\n' "$out" | grep 'ref2.md	')" "toc=no"
assert_contains "anchors deep in the body = toc no" "$(printf '%s\n' "$out" | grep 'ref3.md	')" "toc=no"
assert_contains "one-line compact TOC = toc yes" "$(printf '%s\n' "$out" | grep 'ref4.md	')" "toc=yes"

out="$(bash "$SCRIPT" "$d4" "$d4/ref.md" 2>&1)"
n="$(printf '%s\n' "$out" | grep -c "file	$d4/ref.md	")"
if [[ "$n" == "1" ]]; then
  pass "duplicate target deduplicated"
else
  fail "duplicate target deduplicated" "1 file record" "$n file records"
fi

d5="$(fixture_dir)"
mkdir -p "$d5/evals/fixtures/sample-skill/context"
{
  printf -- '---\ndescription: x\n---\n\n## Hub\n\n[bare](context/x.md)\n'
} >"$d5/evals/fixtures/sample-skill/SKILL.md"
{
  printf '# X\n\nSpoke.\n'
} >"$d5/evals/fixtures/sample-skill/context/x.md"
{
  printf '# Top\n\nOutside fixtures.\n'
} >"$d5/top.md"

out="$(bash "$SCRIPT" "$d5" 2>&1)"
assert_contains "corpus sweep sees non-fixture file" "$out" "file	$d5/top.md"
assert_not_contains "corpus sweep excludes evals/fixtures" "$out" "sample-skill"

out="$(bash "$SCRIPT" "$d5/evals/fixtures/sample-skill" 2>&1)"
assert_contains "explicit fixture-dir descent scans it" "$out" "file	$d5/evals/fixtures/sample-skill/SKILL.md"
assert_contains "explicit fixture-dir descent runs hub analysis" "$out" "pointer	$d5/evals/fixtures/sample-skill/SKILL.md"

droot="$(fixture_dir)"
mkdir -p "$droot/.git" "$droot/pkg"
printf '# Root\n\n- fact\n' >"$droot/AGENTS.md"
printf '@AGENTS.md\n' >"$droot/CLAUDE.md"
printf '# Nested\n\n- local\n' >"$droot/pkg/AGENTS.md"

out="$(cd /tmp && bash "$SCRIPT" "$droot/AGENTS.md" "$droot/CLAUDE.md" "$droot/pkg/AGENTS.md")"
assert_contains "absolute root AGENTS.md is always-loaded" \
  "$(printf '%s\n' "$out" | grep "$droot/AGENTS.md")" "tier=always"
assert_contains "absolute root CLAUDE.md importing AGENTS.md is always-loaded" \
  "$(printf '%s\n' "$out" | grep "$droot/CLAUDE.md")" "tier=always"
nested="$(printf '%s\n' "$out" | grep "$droot/pkg/AGENTS.md")"
assert_contains "absolute nested AGENTS.md stays invocation" "$nested" "tier=invocation"
assert_not_contains "absolute nested AGENTS.md is not always-loaded" "$nested" "tier=always"

out="$(cd /tmp && bash "$SCRIPT" "$droot")"
assert_contains "directory scan root AGENTS.md is always-loaded" \
  "$(printf '%s\n' "$out" | grep "$droot/AGENTS.md")" "tier=always"
nested="$(printf '%s\n' "$out" | grep "$droot/pkg/AGENTS.md")"
assert_contains "directory scan nested AGENTS.md stays invocation" "$nested" "tier=invocation"
assert_not_contains "directory scan nested AGENTS.md is not always-loaded" "$nested" "tier=always"

out="$(cd "$droot" && bash "$SCRIPT" AGENTS.md)"
assert_contains "bare root AGENTS.md is always-loaded" \
  "$(printf '%s\n' "$out" | grep '^file')" "tier=always"

printf '# Memory\n' >"$droot/MEMORY.md"
out="$(cd /tmp && bash "$SCRIPT" "$droot/MEMORY.md")"
assert_contains "absolute repository-root MEMORY.md is not always-loaded" \
  "$(printf '%s\n' "$out" | grep '^file')" "tier=invocation"

dptr="$(fixture_dir)"
mkdir -p "$dptr/docs"
printf '# Testing\n\nRun the suite.\n' >"$dptr/docs/testing.md"
# shellcheck disable=SC2016  # literal backticks are the pointer form under test
cat >"$dptr/AGENTS.md" <<'EOF'
# Instructions

Read `docs/testing.md` before running the suite.
The suite section is `docs/testing.md#run`.
See `docs/missing.md` when the path is gone.
Also [gone](gone.md) for the link form.
Run `git status` first.
Pass `--force` to rebuild.
The token `SKILL.md` is not a path.
EOF

out="$(cd /tmp && bash "$SCRIPT" "$dptr/AGENTS.md")"
assert_contains "backtick path to an existing file resolves" "$out" \
  $'pointer\t'"$dptr/AGENTS.md"$'\t3\tdocs/testing.md\tresolved=yes'
assert_contains "backtick path anchor resolves like a markdown link" "$out" \
  $'pointer\t'"$dptr/AGENTS.md"$'\t4\tdocs/testing.md\tresolved=yes'
assert_contains "backtick path to a missing file is unresolved" "$out" \
  $'pointer\t'"$dptr/AGENTS.md"$'\t5\tdocs/missing.md\tresolved=no'
assert_contains "broken markdown link is unresolved the same way" "$out" \
  $'pointer\t'"$dptr/AGENTS.md"$'\t6\tgone.md\tresolved=no'
assert_contains "backtick and link pointers are both counted" "$out" \
  $'pointers=4\tunresolved=2'
assert_not_contains "command backtick is not a pointer" "$out" "git status"
assert_not_contains "flag backtick is not a pointer" "$out" "--force"
assert_not_contains "short-token backtick is not a pointer" "$out" "SKILL.md"

dhub="$(fixture_dir)"
mkdir -p "$dhub/context"
printf '# Detail\n' >"$dhub/context/detail.md"
# shellcheck disable=SC2016  # literal backticks are the pointer form under test
printf '# Hub\n\nSee `context/detail.md#section`.\n' >"$dhub/SKILL.md"
out="$(cd /tmp && bash "$SCRIPT" "$dhub")"
assert_not_contains "anchored backtick spoke is not an orphan" "$out" $'orphan\t'"$dhub/context/detail.md"

drepo="$(fixture_dir)"
sk="$drepo/plugins/p/skills/s"
mkdir -p "$drepo/.git" "$drepo/docs" "$drepo/plugins/p/.claude-plugin" "$drepo/plugins/p/reference" "$sk/reference" "$sk/context"
printf '{}\n' >"$drepo/plugins/p/.claude-plugin/plugin.json"
printf '# Shared\n' >"$drepo/plugins/p/reference/shared.md"
printf '# Guide\n' >"$drepo/docs/guide.md"
printf '# Rooted\n' >"$sk/reference/rooted.md"
printf '# Skilled\n' >"$sk/context/skilled.md"
# shellcheck disable=SC2016  # literal tokens and backticks are the pointer forms under test
cat >"$sk/SKILL.md" <<'EOF'
# Hub

Read [shared](${CLAUDE_PLUGIN_ROOT}/reference/shared.md) first.
Then `${CLAUDE_PLUGIN_ROOT}/skills/s/reference/rooted.md` at step 2.
Then `${CLAUDE_SKILL_DIR}/context/skilled.md` at step 3.
The repository rule is `docs/guide.md`.
State lives in `${CLAUDE_PLUGIN_DATA}/state.md`.
Missing: `${CLAUDE_PLUGIN_ROOT}/reference/gone.md`.
Plugin-relative: `reference/shared.md` and `skills/s/context/plug.md`.
EOF
printf '# Plug\n' >"$sk/context/plug.md"
mkdir -p "$sk/templates"
# shellcheck disable=SC2016  # literal backticks are the pointer form under test
printf '# Template\n\nFill per `context/skilled.md`.\n' >"$sk/templates/t.md"
# shellcheck disable=SC2016  # literal backticks are the pointer form under test
printf '# Changelog\n\n- moved `context/never-there.md`\n' >"$drepo/plugins/p/CHANGELOG.md"
for scan in "$drepo/plugins" "$sk"; do
  out="$(cd /tmp && bash "$SCRIPT" "$scan")"
  assert_contains "plugin-root link token resolves ($scan)" "$out" \
    $'\t3\t${CLAUDE_PLUGIN_ROOT}/reference/shared.md\tresolved=yes'
  assert_contains "plugin-root backtick token resolves ($scan)" "$out" \
    $'\t4\t${CLAUDE_PLUGIN_ROOT}/skills/s/reference/rooted.md\tresolved=yes'
  assert_contains "skill-dir token resolves ($scan)" "$out" \
    $'\t5\t${CLAUDE_SKILL_DIR}/context/skilled.md\tresolved=yes'
  assert_contains "repo-root docs path resolves ($scan)" "$out" $'\t6\tdocs/guide.md\tresolved=yes'
  assert_not_contains "runtime data token is not a pointer ($scan)" "$out" 'CLAUDE_PLUGIN_DATA'
  assert_contains "missing token target stays unresolved ($scan)" "$out" \
    $'\t8\t${CLAUDE_PLUGIN_ROOT}/reference/gone.md\tresolved=no'
  assert_not_contains "plugin-root spoke is not an orphan ($scan)" "$out" $'orphan\t'"$sk/reference/rooted.md"
  assert_not_contains "skill-dir spoke is not an orphan ($scan)" "$out" $'orphan\t'"$sk/context/skilled.md"
  assert_contains "plugin-relative path resolves ($scan)" "$out" $'\t9\treference/shared.md\tresolved=yes'
  assert_not_contains "plugin-relative spoke is not an orphan ($scan)" "$out" $'orphan\t'"$sk/context/plug.md"
  assert_contains "skill-relative path from a subfolder resolves ($scan)" "$out" \
    $'pointer\t'"$sk/templates/t.md"$'\t3\tcontext/skilled.md\tresolved=yes'
done
out="$(cd /tmp && bash "$SCRIPT" "$drepo/plugins")"
assert_not_contains "CHANGELOG.md is not scanned" "$out" "never-there.md"

printf '# Spoke\n\nBack to [hub](SKILL.md).\n' >"$sk/context/back.md"
out="$(cd /tmp && bash "$SCRIPT" "$sk/context/back.md")"
assert_contains "markdown link resolves only from its own folder" "$out" $'\t3\tSKILL.md\tresolved=no'

dloose="$(fixture_dir)"
# shellcheck disable=SC2016  # literal tokens are the pointer forms under test
printf '# Loose\n\nSee [x](${CLAUDE_SKILL_DIR}/context/x.md) and `${CLAUDE_PLUGIN_ROOT}/reference/y.md`.\n' >"$dloose/CLAUDE.md"
out="$(cd /tmp && bash "$SCRIPT" "$dloose/CLAUDE.md")"
assert_contains "skill-dir token with no skill root is unresolved" "$out" \
  $'\t3\t${CLAUDE_SKILL_DIR}/context/x.md\tresolved=no'
assert_contains "plugin-root token with no plugin root is unresolved" "$out" \
  $'\t3\t${CLAUDE_PLUGIN_ROOT}/reference/y.md\tresolved=no'
mkdir -p "$dloose/reference"
printf '# Y\n' >"$dloose/reference/y.md"
out="$(cd /tmp && bash "$SCRIPT" "$dloose/CLAUDE.md")"
assert_contains "rootless token never resolves beside the citing file" "$out" \
  $'\t3\t${CLAUDE_PLUGIN_ROOT}/reference/y.md\tresolved=no'
out="$(cd "$drepo" && bash "$SCRIPT" plugins/p/skills/s)"
assert_not_contains "relative scan: token spoke is not an orphan" "$out" $'orphan\tplugins/p/skills/s/reference/rooted.md'

printf '\n%d cases, %d failed\n' "$CASE_NUM" "$FAILED"
exit "$((FAILED > 0 ? 1 : 0))"
