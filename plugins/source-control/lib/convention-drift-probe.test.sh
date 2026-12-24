#!/usr/bin/env bash
# test-scope: plugins/source-control/lib/resolve-convention-pattern.sh plugins/source-control/lib/yaml-subset.awk plugins/source-control/skills/setup/SKILL.md

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
RESOLVER="$PLUGIN_ROOT/lib/resolve-convention-pattern.sh"
SETUP_SKILL="$PLUGIN_ROOT/skills/setup/SKILL.md"
TEST_TMPDIR="$(mktemp -d)" || exit 2
TEST_TMPDIR="$(cd "$TEST_TMPDIR" && pwd -P)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=../scripts/test-helpers.sh
source "$SCRIPT_DIR/../scripts/test-helpers.sh"

WELL_KNOWN="docs/conventions/source-control/commit-convention.yml"

neutral_repo() {
  local repo
  repo="$(mkrepo)" || exit 2
  mkdir -p "$repo/${WELL_KNOWN%/*}"
  printf '%s\n' "$@" >"$repo/$WELL_KNOWN"
  git -C "$repo" add -- "$WELL_KNOWN"
  printf '%s' "$repo"
}

probe() {
  sh "$RESOLVER" "$1" subject_pattern 2>"$TEST_TMPDIR/probe.err"
}

assert_contains "setup check's drift probe runs the resolver this plugin ships" \
  "$(<"$SETUP_SKILL")" "sh \"\${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-pattern.sh\" \"\$REPO_ROOT\" subject_pattern"
assert_file_exists "the resolver ships in the plugin" "$RESOLVER"
assert_file_exists "its parser sits beside it" "$PLUGIN_ROOT/lib/yaml-subset.awk"

repo="$(neutral_repo "subject_pattern: '^OK-[0-9]+: .+'")" || exit 2
out="$(probe "$repo")"
assert_exit "a healthy neutral file round-trips: exit 0" 0 "$?"
assert_eq "a healthy neutral file round-trips: its pattern" '^OK-[0-9]+: .+' "$out"

repo="$(neutral_repo 'dialect: pcre' "subject_pattern: '^\\d+: .+'")" || exit 2
out="$(probe "$repo")"
assert_exit "a non-posix-ere dialect disables enforcement: exit 1" 1 "$?"
assert_eq "a non-posix-ere dialect prints no pattern" "" "$out"
assert_contains "a non-posix-ere dialect prints the resolver's diagnostic" \
  "$(<"$TEST_TMPDIR/probe.err")" "$WELL_KNOWN declares dialect 'pcre'"

repo="$(neutral_repo "subject_pattern: ''")" || exit 2
probe "$repo" >/dev/null
assert_exit "an empty key disables enforcement: exit 1" 1 "$?"
assert_contains "an empty key prints the resolver's diagnostic" \
  "$(<"$TEST_TMPDIR/probe.err")" "carries 'subject_pattern' with an empty value"

repo="$(mkrepo)" || exit 2
mkdir -p "$repo/.claude"
printf '## convention_source\nmissing.yml\n' >"$repo/.claude/source-control.md"
git -C "$repo" add -- .claude/source-control.md
probe "$repo" >/dev/null
assert_exit "a retired convention_source pointer to a missing file is not read: exit 1" 1 "$?"
assert_silent "a retired convention_source pointer prints no diagnostic" "$(<"$TEST_TMPDIR/probe.err")"

printf '\nResults: %d passed, %d failed, %d skipped\n' "$((CASE_NUM - FAILED))" "$FAILED" "$SKIP_CASES"
[[ $FAILED -eq 0 ]] || exit 1
exit 0
