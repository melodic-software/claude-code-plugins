#!/usr/bin/env bash
set -uo pipefail

unset GITHUB_EVENT_NAME MERGE_GROUP_BASE_SHA CHANGELOG_PR_HEAD CHANGELOG_HEAD_REF \
  CHANGELOG_PR_AUTHOR GITHUB_REPOSITORY

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SELF_DIR/check-changelog-fragments.sh"
. "$SELF_DIR/test-git-helpers.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/api-budget-library.sh
. "$SELF_DIR/lib/api-budget-library.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

f=""

base_fixture() {
  local dir name
  fixture_tree::build "$1" --sut "$SCRIPT" --git --plugins --label fragments || return 1
  dir="${!1}"
  shift
  for name in alpha beta; do
    mkdir -p "$dir/plugins/$name/.claude-plugin" "$dir/plugins/$name/skills"
    printf '{\n  "name": "%s",\n  "version": "1.0.0"\n}\n' "$name" >"$dir/plugins/$name/.claude-plugin/plugin.json"
    printf '# Changelog\n\n## [1.0.0] - 2026-10-01\n\n### Added\n\n- First.\n' >"$dir/plugins/$name/CHANGELOG.md"
    printf 'v1\n' >"$dir/plugins/$name/skills/a.md"
  done
  printf '%s\n' '# fragment mode' "$@" >"$dir/scripts/fragment-plugins.txt"
  git_test_config "$dir" add -A
  git_test_config "$dir" commit -qm base
  git_test_config "$dir" branch -q -M main
}

fragment() {
  local dir="$1" plugin="$2" name="$3" bump="$4" body="${5-### Fixed

- A fix.}"
  mkdir -p "$dir/.changes/$plugin"
  printf -- '---\nbump: %s\n---\n\n%s\n' "$bump" "$body" >"$dir/.changes/$plugin/$name.md"
}

commit() { git_test_config "$1" add -A && git_test_config "$1" commit -qm "$2"; }

HEAD_REF=""
run_gate() (
  cd "$1" && shift && CHANGELOG_HEAD_REF="$HEAD_REF" bash scripts/check-changelog-fragments.sh "$@"
)

expect() {
  local label="$1" want="$2" needle="$3" fixture="$4" out rc
  shift 4
  out="$(run_gate "$fixture" "$@" 2>&1)"
  rc=$?
  if ((rc == want)) && [[ "$out" == *"$needle"* ]]; then
    ok "$label"
  else
    fail "$label: want rc=$want and '$needle', got rc=$rc: $out"
  fi
}

base_fixture f alpha
expect "--check passes with no .changes/ directory" 0 "All 0 changelog fragment(s)" "$f" --check
fragment "$f" alpha feat-x-0123abcd minor
fragment "$f" alpha fix-y-89abcdef none "Test-only change; nothing ships."
expect "--check passes valid minor and none fragments" 0 "All 2 changelog fragment(s)" "$f" --check
rm -rf "$f"

base_fixture f alpha
fragment "$f" beta feat-x-0123abcd minor
expect "--check rejects a fragment for a plugin not in fragment mode" 1 "NOT IN FRAGMENT MODE: .changes/beta/" "$f" --check
rm -rf "$f"

base_fixture f alpha
fragment "$f" gamma feat-x-0123abcd minor
expect "--check rejects a fragment for an unknown plugin" 1 "UNKNOWN PLUGIN" "$f" --check
rm -rf "$f"

base_fixture f alpha
fragment "$f" alpha feat-x minor
expect "--check rejects a name without the 8-hex suffix" 1 "FRAGMENT NAME" "$f" --check
rm -rf "$f"

base_fixture f alpha
mkdir -p "$f/.changes"
printf 'x\n' >"$f/.changes/stray.md"
expect "--check rejects a file directly under .changes/" 1 "MISPLACED FRAGMENT" "$f" --check
rm -rf "$f"

base_fixture f alpha
fragment "$f" alpha feat-x-0123abcd huge
expect "--check rejects an unknown bump level" 1 "bump must be major, minor, patch or none" "$f" --check
rm -rf "$f"

base_fixture f alpha
mkdir -p "$f/.changes/alpha"
printf -- '---\nbump: patch\nscope: x\n---\n\n### Fixed\n\n- x\n' >"$f/.changes/alpha/feat-x-0123abcd.md"
expect "--check rejects a front matter key other than bump" 1 "a key other than bump" "$f" --check
rm -rf "$f"

base_fixture f alpha
mkdir -p "$f/.changes/alpha"
printf '### Fixed\n\n- x\n' >"$f/.changes/alpha/feat-x-0123abcd.md"
expect "--check rejects a fragment without front matter" 1 "must open with ---" "$f" --check
rm -rf "$f"

base_fixture f alpha
fragment "$f" alpha feat-x-0123abcd patch "### Tweaked

- x"
expect "--check rejects an unknown section" 1 'unknown section "### Tweaked"' "$f" --check
rm -rf "$f"

base_fixture f alpha
fragment "$f" alpha feat-x-0123abcd patch "Just prose."
expect "--check rejects a release fragment with no ### section" 1 "no ### section" "$f" --check
rm -rf "$f"

base_fixture f alpha
fragment "$f" alpha feat-x-0123abcd patch "### Fixed

### Added

- x"
expect "--check rejects an empty section" 1 'section "### Fixed" is empty' "$f" --check
rm -rf "$f"

base_fixture f alpha
fragment "$f" alpha feat-x-0123abcd patch "## [9.9.9]

### Fixed

- x"
expect "--check rejects a ## heading in the body" 1 "would break the CHANGELOG structure" "$f" --check
rm -rf "$f"

base_fixture f alpha
fragment "$f" alpha feat-x-0123abcd patch "### Fixed

- a \`<!-- d5 finding=\` marker"
fragment "$f" alpha feat-y-89abcdef patch "### Fixed

- a \`<!-- d5 finding=<#> ... -->\` marker"
expect "--check rejects an unclosed <!-- and passes a closed one" 1 "feat-x-0123abcd.md: <!-- is never closed with -->" "$f" --check
out="$(run_gate "$f" --check 2>&1)"
if [[ "$out" == *"feat-y-89abcdef.md: <!--"* ]]; then
  fail "a closed <!-- ... --> should pass: $out"
else
  ok "a closed <!-- ... --> in a fragment passes"
fi
rm -rf "$f"

base_fixture f alpha
fragment "$f" alpha feat-x-0123abcd none ""
expect "--check rejects a none fragment without a reason" 1 "no line saying why" "$f" --check
rm -rf "$f"

ed=$'\xe2\x80\x94'
base_fixture f alpha beta
printf '%s\n' '# purged' 'plugins/alpha/CHANGELOG.md' 'docs/*.md' >"$f/scripts/em-dash-purged-paths.txt"
fragment "$f" alpha feat-x-0123abcd patch "### Fixed

- A fix ${ed} with an aside."
expect "--check rejects an em dash for a plugin whose CHANGELOG.md is listed" 1 "FRAGMENT EM DASH: .changes/alpha/feat-x-0123abcd.md: - A fix" "$f" --check
expect "--check names the list and the fix" 1 "is listed in scripts/em-dash-purged-paths.txt" "$f" --check
fragment "$f" alpha feat-x-0123abcd patch "### Fixed

- A fix for \`a ${ed} b\`.

\`\`\`text
x ${ed} y
\`\`\`"
expect "--check rejects an em dash inside inline code and a fenced block too" 1 "FRAGMENT EM DASH: .changes/alpha/feat-x-0123abcd.md: x " "$f" --check
rm -f "$f/.changes/alpha/feat-x-0123abcd.md"
fragment "$f" beta feat-x-0123abcd patch "### Fixed

- A fix ${ed} with an aside."
expect "--check accepts an em dash for a plugin whose CHANGELOG.md is not listed" 0 "All 1 changelog fragment(s)" "$f" --check
printf '%s\n' 'plugins/*/CHANGELOG.md' >"$f/scripts/em-dash-purged-paths.txt"
expect "--check matches a glob entry in the purged list" 1 "FRAGMENT EM DASH: .changes/beta/" "$f" --check
printf '%s\n' 'plugins/*' >"$f/scripts/em-dash-purged-paths.txt"
expect "--check keeps a glob's * inside one path component" 0 "All 1 changelog fragment(s)" "$f" --check
rm -f "$f/.changes/beta/feat-x-0123abcd.md"
fragment "$f" beta feat-x-0123abcd none "Reason ${ed} never copied into the CHANGELOG."
printf '%s\n' 'plugins/beta/CHANGELOG.md' >"$f/scripts/em-dash-purged-paths.txt"
expect "--check accepts an em dash in a bump: none reason, which no release copies" 0 "All 1 changelog fragment(s)" "$f" --check
rm -rf "$f"

base_fixture f alpha
git_test_config "$f" checkout -qb feat/x
printf 'v2\n' >"$f/plugins/alpha/skills/a.md"
commit "$f" change
expect "--check-required fails a fragment-mode change with no fragment" 1 "MISSING FRAGMENT: this change set changes files under plugins/alpha/" "$f" --check-required main
fragment "$f" alpha feat-x-0123abcd patch
commit "$f" fragment
expect "--check-required passes once a fragment is added" 0 "has a fragment" "$f" --check-required main
rm -rf "$f"

base_fixture f alpha
git_test_config "$f" checkout -qb feat/x
printf 'v2\n' >"$f/plugins/beta/skills/a.md"
commit "$f" change
expect "--check-required leaves a plugin not in fragment mode alone" 0 "has a fragment" "$f" --check-required main
rm -rf "$f"

base_fixture f alpha
fragment "$f" alpha feat-x-0123abcd patch
commit "$f" pending
git_test_config "$f" checkout -qb feat/y
printf 'v2\n' >"$f/plugins/alpha/skills/a.md"
fragment "$f" alpha feat-x-0123abcd none "Edited reason."
commit "$f" edit
expect "--check-required counts an edited fragment as covering the change" 0 "has a fragment" "$f" --check-required main
rm -rf "$f"

base_fixture f alpha
git_test_config "$f" checkout -qb feat/x
printf '{\n  "name": "alpha",\n  "version": "1.0.1"\n}\n' >"$f/plugins/alpha/.claude-plugin/plugin.json"
printf '# Changelog\n\n## [1.0.1] - 2026-10-02\n\n### Fixed\n\n- x\n\n## [1.0.0] - 2026-10-01\n\n### Added\n\n- First.\n' >"$f/plugins/alpha/CHANGELOG.md"
commit "$f" release
expect "--check-required asks a non-release change set that bumps by hand for a fragment" 1 "MISSING FRAGMENT: this change set changes files under plugins/alpha/" "$f" --check-required main
HEAD_REF=release/plugins
expect "--check-required exempts the release pull request's version-only manifest edit and CHANGELOG.md" 0 "has a fragment" "$f" --check-required main
HEAD_REF=release/plugins-fork
expect "--check-required grants the exemption to the exact release branch only" 1 "MISSING FRAGMENT" "$f" --check-required main
HEAD_REF=""
rm -rf "$f"

base_fixture f alpha
git_test_config "$f" checkout -qb feat/x
printf '# Changelog\n\n## [1.0.0] - 2026-10-01\n\n### Added\n\n- First, reworded.\n' >"$f/plugins/alpha/CHANGELOG.md"
commit "$f" reword
expect "--check-required asks for a fragment when a non-release change set edits CHANGELOG.md" 1 "MISSING FRAGMENT" "$f" --check-required main
fragment "$f" alpha feat-x-0123abcd none "Changelog wording only."
commit "$f" fragment
expect "--check-required accepts a bump: none fragment for a CHANGELOG.md edit" 0 "has a fragment" "$f" --check-required main
rm -rf "$f"

base_fixture f alpha
git_test_config "$f" checkout -qb release/plugins
printf 'v2\n' >"$f/plugins/alpha/skills/a.md"
commit "$f" smuggled
HEAD_REF=release/plugins
expect "--check-required still asks the release pull request for a fragment for a shipped file" 1 "MISSING FRAGMENT" "$f" --check-required main
HEAD_REF=""
rm -rf "$f"

base_fixture f alpha
git_test_config "$f" checkout -qb feat/x
printf '{\n  "name": "alpha",\n  "version": "1.0.0",\n  "description": "new"\n}\n' >"$f/plugins/alpha/.claude-plugin/plugin.json"
commit "$f" describe
expect "--check-required treats a manifest edit beyond version as shipped" 1 "MISSING FRAGMENT" "$f" --check-required main
rm -rf "$f"

base_fixture f alpha
git_test_config "$f" checkout -qb feat/x
fragment "$f" alpha feat-x-0123abcd patch
commit "$f" mine
git_test_config "$f" checkout -q main
fragment "$f" alpha feat-x-0123abcd minor
commit "$f" theirs
git_test_config "$f" checkout -q feat/x
expect "--check-required rejects an added fragment whose path exists on the base" 1 "FRAGMENT PATH TAKEN: .changes/alpha/feat-x-0123abcd.md" "$f" --check-required main
rm -rf "$f"

shared_copy_fixture() {
  base_fixture f alpha
  cp "$SELF_DIR/sync-shared-copies.sh" "$f/scripts/"
  mkdir -p "$f/lib" "$f/plugins/alpha/lib"
  printf 'v1\n' >"$f/lib/shared.sh"
  printf 'lib/shared.sh plugins/alpha/lib/shared.sh\n' >"$f/scripts/shared-copies.txt"
  fragment "$f" alpha pending-0123abcd patch
  (cd "$f" && bash scripts/sync-shared-copies.sh >/dev/null)
  commit "$f" shared
  git_test_config "$f" checkout -qb feat/x
  printf 'v2\n' >"$f/lib/shared.sh"
  (cd "$f" && bash scripts/sync-shared-copies.sh >/dev/null)
}

both_answer() {
  local label="$1" want="$2" needle="$3" rc=0
  commit "$f" change
  expect "--check-required $label" "$want" "$needle" "$f" --check-required main
  (cd "$f" && bash scripts/sync-shared-copies.sh --check-bump main >/dev/null 2>&1) || rc=$?
  if ((rc == want)); then
    ok "sync-shared-copies.sh --check-bump $label"
  else
    fail "sync-shared-copies.sh --check-bump $label: want rc=$want, got rc=$rc"
  fi
}

shared_copy_fixture
fragment "$f" alpha feat-x-89abcdef none "Shared file only."
both_answer "refuses a bump: none fragment for a changed shared copy" 1 \
  "UNRELEASED SHARED COPY: this change set changes plugins/alpha/lib/shared.sh"
fragment "$f" alpha feat-x-89abcdef patch
expect "--check-required reads the committed fragment, not an uncommitted edit" 1 "UNRELEASED SHARED COPY" "$f" --check-required main
fragment "$f" alpha feat-x-89abcdef Patch
both_answer "refuses a fragment with an invalid bump for a changed shared copy" 1 "UNRELEASED SHARED COPY"
git_test_config "$f" rm -q .changes/alpha/feat-x-89abcdef.md
fragment "$f" alpha pending-0123abcd patch "### Fixed

- Reworded."
both_answer "refuses an edited pending fragment for a changed shared copy" 1 "UNRELEASED SHARED COPY"
(cd "$f" && bash "$SELF_DIR/new-changelog-fragment.sh" --stdin alpha patch >/dev/null <<<'### Changed

- Shared file synced.')
both_answer "accepts the patch fragment the refusal asks for" 0 "has a fragment"
rm -rf "$f"

shared_copy_fixture
git_test_config "$f" checkout -q -- lib plugins
printf 'v2\n' >"$f/plugins/alpha/skills/a.md"
fragment "$f" alpha feat-x-89abcdef none "No shared copy changed."
both_answer "accepts a bump: none fragment in a carrier whose shared copies did not change" 0 "has a fragment"
printf 'lib/missing.sh plugins/alpha/lib/missing.sh\n' >"$f/scripts/shared-copies.txt"
commit "$f" broken-registry
expect "--check-required does not list the shared copies when no changed file can be one" 0 "has a fragment" "$f" --check-required main
printf 'v2\n' >"$f/plugins/alpha/lib/missing.sh"
commit "$f" changed-copy
expect "--check-required refuses to pass when it cannot list the shared copies" 2 "Refusing to pass without checking the shared copies" "$f" --check-required main
rm -rf "$f"

shared_copy_fixture
git_test_config "$f" checkout -q -- lib plugins
printf 'part\n' >"$f/lib/part.sh"
printf 'lib/shared.sh lib/part.sh\n' >"$f/scripts/shared-copy-parts.txt"
(cd "$f" && bash scripts/sync-shared-copies.sh >/dev/null)
fragment "$f" alpha feat-x-89abcdef none "Shared part only."
both_answer "refuses a bump: none fragment for a changed part of a shared copy" 1 \
  "UNRELEASED SHARED COPY: this change set changes plugins/alpha/lib/part.sh"
rm -rf "$f"

shared_copy_fixture
hostile="\$(touch\${IFS}pwned)"
mkdir -p "$f/plugins/$hostile/.claude-plugin"
printf '{"name": "hostile"}\n' >"$f/plugins/$hostile/.claude-plugin/plugin.json"
printf '%s\n' "$hostile" >>"$f/scripts/fragment-plugins.txt"
printf 'lib/shared.sh plugins/%s/lib/shared.sh\n' "$hostile" >>"$f/scripts/shared-copies.txt"
(cd "$f" && bash scripts/sync-shared-copies.sh >/dev/null)
fragment "$f" alpha feat-x-89abcdef patch
fragment "$f" "$hostile" feat-x-89abcdef none "Shared file only."
commit "$f" hostile-name
expect "--check-required reports a plugin whose name holds a command" 1 "UNRELEASED SHARED COPY" "$f" --check-required main
fragment "$f" "$hostile" feat-y-89abcdef patch
commit "$f" hostile-release
expect "--check-required accepts a release of a plugin whose name holds a command" 0 "has a fragment" "$f" --check-required main
if [[ -e "$f/pwned" ]]; then
  fail "--check-required ran the command in a plugin's name"
else
  ok "--check-required does not run the command in a plugin's name"
fi
rm -rf "$f"

expect_from_tools() {
  local data="$f" out rc
  out="$(CHECK_DATA_ROOT="$data" bash "$tools/scripts/check-changelog-fragments.sh" --check-required main 2>&1)"
  rc=$?
  if ((rc == $2)) && [[ "$out" == *"$3"* ]]; then
    ok "--check-required from another checkout $1"
  else
    fail "--check-required from another checkout $1: want rc=$2 and '$3', got rc=$rc: $out"
  fi
}

shared_copy_fixture
tools="$f.tools"
git_test_config "$f" worktree add -q "$tools" main
fragment "$f" alpha feat-x-89abcdef none "Shared file only."
commit "$f" change
expect_from_tools "refuses a bump: none fragment for a changed shared copy" 1 "UNRELEASED SHARED COPY"
printf 'new\n' >"$f/lib/new.sh"
printf 'lib/new.sh plugins/alpha/lib/new.sh\n' >"$f/scripts/shared-copies.txt"
(cd "$f" && bash scripts/sync-shared-copies.sh >/dev/null)
commit "$f" register-another
expect_from_tools "does not pass a shared copy that only the checked tree registers" 2 "does not register the same shared copies"
expect "--check-required from inside the checked tree gives the answer" 1 "plugins/alpha/lib/new.sh, a copy of a shared file" "$f" --check-required main
git_test_config "$f" rm -q plugins/alpha/lib/new.sh
: >"$f/scripts/shared-copies.txt"
commit "$f" register-none
expect_from_tools "accepts a file that the checked tree no longer registers" 0 "has a fragment"
rm -rf "$f" "$tools"

release_branch() {
  fragment "$1" alpha feat-x-0123abcd minor
  commit "$1" pending
  git_test_config "$1" checkout -qb release/plugins
  git_test_config "$1" rm -q .changes/alpha/feat-x-0123abcd.md
  printf '{\n  "name": "alpha",\n  "version": "1.1.0"\n}\n' >"$1/plugins/alpha/.claude-plugin/plugin.json"
  commit "$1" release
}

base_fixture f alpha beta
release_branch "$f"
expect "--check-release passes when every fragment for a bumped plugin is consumed" 0 "for the 1 plugin(s) it bumps" "$f" --check-release main
git_test_config "$f" checkout -q main
fragment "$f" alpha late-z-fedcba98 patch
fragment "$f" beta late-z-fedcba98 patch
commit "$f" late
git_test_config "$f" checkout -q release/plugins
expect "--check-release passes when the base only added fragments after the release was cut" 0 "for the 1 plugin(s) it bumps" "$f" --check-release main
rm -rf "$f"

base_fixture f alpha
release_branch "$f"
git_test_config "$f" checkout -q main
fragment "$f" alpha feat-x-0123abcd minor "### Added

- Reworded after the release was cut."
commit "$f" edit-consumed
git_test_config "$f" checkout -q release/plugins
expect "--check-release fails when a consumed fragment was edited on the base after the cut" 1 "EDITED FRAGMENT: .changes/alpha/feat-x-0123abcd.md" "$f" --check-release main
rm -rf "$f"

base_fixture f alpha
release_branch "$f"
git_test_config "$f" checkout -q main
git_test_config "$f" rm -q .changes/alpha/feat-x-0123abcd.md
commit "$f" remove-consumed
git_test_config "$f" checkout -q release/plugins
expect "--check-release fails when a consumed fragment was removed on the base after the cut" 1 "REMOVED FRAGMENT: .changes/alpha/feat-x-0123abcd.md" "$f" --check-release main
rm -rf "$f"

base_fixture f alpha
release_branch "$f"
printf '# Changelog\n\n## [1.1.0] - 2026-10-02\n\n### Fixed\n\n- A fix.\n\n## [1.0.0] - 2026-10-01\n\n### Added\n\n- First.\n' >"$f/plugins/alpha/CHANGELOG.md"
commit "$f" "release changelog"
git_test_config "$f" checkout -q main
printf '# Changelog\n\n## [1.0.0] - 2026-10-01\n\n### Added\n\n- First, reworded.\n' >"$f/plugins/alpha/CHANGELOG.md"
commit "$f" changelog-on-main
git_test_config "$f" checkout -q release/plugins
expect "--check-release fails when a released CHANGELOG.md changed on the base after the cut" 1 "CHANGED ON BASE: plugins/alpha/CHANGELOG.md" "$f" --check-release main
rm -rf "$f"

base_fixture f alpha
release_branch "$f"
git_test_config "$f" checkout -q main
printf '{\n  "name": "alpha",\n  "version": "1.0.1"\n}\n' >"$f/plugins/alpha/.claude-plugin/plugin.json"
commit "$f" version-on-main
git_test_config "$f" checkout -q release/plugins
expect "--check-release fails when a released plugin.json version changed on the base after the cut" 1 "CHANGED ON BASE: plugins/alpha/.claude-plugin/plugin.json" "$f" --check-release main
rm -rf "$f"

base_fixture f alpha beta
release_branch "$f"
git_test_config "$f" checkout -q main
fragment "$f" beta late-z-fedcba98 patch
commit "$f" "fragment for beta"
git_test_config "$f" checkout -q release/plugins
git_test_config "$f" merge -q --no-edit main
mkdir -p "$f/plugins/beta/evals/case/.claude-plugin"
printf '{\n  "name": "beta",\n  "version": "0.0.0"\n}\n' >"$f/plugins/beta/evals/case/.claude-plugin/plugin.json"
commit "$f" "nested eval fixture manifest"
out="$(run_gate "$f" --check-release main 2>&1)"
if [[ "$out" != *".changes/beta/"* ]]; then
  ok "--check-release does not count a nested plugin.json version as a plugin bump"
else
  fail "--check-release should not name beta: $out"
fi
rm -rf "$f"

queue_on() {
  git_test_config "$1" checkout -qb "queue-$2" main
  git_test_config "$1" commit -q --allow-empty -m "queued squash"
}
expect_queue() {
  local out rc
  out="$(cd "$f" && GITHUB_EVENT_NAME=merge_group CHANGELOG_HEAD_REF=release/plugins CHANGELOG_PR_HEAD="$4" \
    bash scripts/check-changelog-fragments.sh --check-release "$5" 2>&1)"
  rc=$?
  if ((rc == $2)) && [[ "$out" == *"$3"* ]]; then ok "$1"; else fail "$1: want rc=$2 and '$3', got rc=$rc: $out"; fi
}

base_fixture f alpha beta
release_branch "$f"
release_head="$(git -C "$f" rev-parse HEAD)"
git_test_config "$f" checkout -q main
fragment "$f" alpha late-z-fedcba98 patch
fragment "$f" beta late-z-fedcba98 patch
commit "$f" late
queue_on "$f" newer
expect_queue "--check-release in the queue passes when the group's base only added newer fragments" 0 "for the 1 plugin(s) it bumps" "$release_head" "$(git -C "$f" rev-parse HEAD^1)"
expect_queue "--check-release in the queue refuses an absent group base" 2 "base ref '' is not a resolvable commit" "$release_head" ""
expect_queue "--check-release in the queue refuses an unreadable group base" 2 "not a resolvable commit" "$release_head" 0000000000000000000000000000000000000000
expect_queue "--check-release in the queue refuses without the queued release's head" 2 "CHANGELOG_PR_HEAD" "" "$(git -C "$f" rev-parse HEAD^1)"
rm -rf "$f"

base_fixture f alpha
release_branch "$f"
release_head="$(git -C "$f" rev-parse HEAD)"
git_test_config "$f" checkout -q main
fragment "$f" alpha feat-x-0123abcd minor "### Added

- Reworded after the release was cut."
commit "$f" edit-consumed
queue_on "$f" edited
expect_queue "--check-release in the queue fails when the group's base edited a consumed fragment" 1 "EDITED FRAGMENT: .changes/alpha/feat-x-0123abcd.md" "$release_head" "$(git -C "$f" rev-parse HEAD^1)"
rm -rf "$f"

base_fixture f alpha
release_branch "$f"
printf '# Changelog\n\n## [1.1.0] - 2026-10-02\n\n### Fixed\n\n- A fix.\n\n## [1.0.0] - 2026-10-01\n\n### Added\n\n- First.\n' >"$f/plugins/alpha/CHANGELOG.md"
commit "$f" "release changelog"
release_head="$(git -C "$f" rev-parse HEAD)"
git_test_config "$f" checkout -q main
printf '# Changelog\n\n## [1.0.0] - 2026-10-01\n\n### Added\n\n- First, reworded.\n' >"$f/plugins/alpha/CHANGELOG.md"
commit "$f" changelog-on-main
queue_on "$f" changelog
expect_queue "--check-release in the queue fails when the group's base changed a released CHANGELOG.md" 1 "CHANGED ON BASE: plugins/alpha/CHANGELOG.md" "$release_head" "$(git -C "$f" rev-parse HEAD^1)"
rm -rf "$f"

base_fixture f alpha
release_branch "$f"
release_head="$(git -C "$f" rev-parse HEAD)"
git_test_config "$f" checkout -q main
git_test_config "$f" rm -q .changes/alpha/feat-x-0123abcd.md
commit "$f" remove-consumed
queue_on "$f" removed
expect_queue "--check-release in the queue fails when the group's base removed a consumed fragment" 1 "REMOVED FRAGMENT: .changes/alpha/feat-x-0123abcd.md" "$release_head" "$(git -C "$f" rev-parse HEAD^1)"
rm -rf "$f"

base_fixture f alpha
release_branch "$f"
release_head="$(git -C "$f" rev-parse HEAD)"
git_test_config "$f" checkout -q main
printf '{\n  "name": "alpha",\n  "version": "1.0.1"\n}\n' >"$f/plugins/alpha/.claude-plugin/plugin.json"
commit "$f" version-on-main
queue_on "$f" version
expect_queue "--check-release in the queue fails when the group's base changed a released plugin.json version" 1 "CHANGED ON BASE: plugins/alpha/.claude-plugin/plugin.json" "$release_head" "$(git -C "$f" rev-parse HEAD^1)"
rm -rf "$f"

convention_fixture() {
  base_fixture "$1" alpha demo || return 1
  mkdir -p "${!1}/docs/$home/demo"
  printf '# Changelog for demo\n\n## 2.0.0 - 2026-10-01\n\nFirst.\n' >"${!1}/docs/$home/demo/CHANGELOG.md"
  printf 'v1\n' >"${!1}/docs/$home/demo/README.md"
  commit "${!1}" convention
}

for home in conventions contracts; do
  convention_fixture f
  fragment "$f" demo feat-x-0123abcd minor
  expect "[$home] --check accepts a fragment for a listed convention" 0 "All 1 changelog fragment(s)" "$f" --check
  rm -rf "$f"

  convention_fixture f
  git_test_config "$f" checkout -qb feat/x
  printf 'v2\n' >"$f/docs/$home/demo/README.md"
  commit "$f" change
  expect "[$home] --check-required fails a listed convention change with no fragment" 1 "MISSING FRAGMENT: this change set changes files under docs/$home/demo/" "$f" --check-required main
  fragment "$f" demo feat-x-0123abcd patch
  commit "$f" fragment
  expect "[$home] --check-required passes a listed convention change once a fragment is added" 0 "has a fragment" "$f" --check-required main
  rm -rf "$f"

  convention_fixture f
  git_test_config "$f" checkout -qb feat/x
  printf 'v2\n' >"$f/docs/$home/demo/README.md"
  printf '%s\n' '# fragment mode' alpha >"$f/scripts/fragment-plugins.txt"
  commit "$f" change
  expect "[$home] --check-required leaves an unlisted convention alone" 0 "has a fragment" "$f" --check-required main
  rm -rf "$f"

  convention_fixture f
  fragment "$f" demo feat-x-0123abcd minor
  commit "$f" pending
  git_test_config "$f" checkout -qb release/plugins
  git_test_config "$f" rm -q .changes/demo/feat-x-0123abcd.md
  printf '# Changelog for demo\n\n## [2.1.0] - 2026-10-02\n\n### Fixed\n\n- A fix.\n\n## 2.0.0 - 2026-10-01\n\nFirst.\n' >"$f/docs/$home/demo/CHANGELOG.md"
  commit "$f" release
  HEAD_REF=release/plugins
  expect "[$home] --check-required exempts the release pull request's convention CHANGELOG.md" 0 "has a fragment" "$f" --check-required main
  HEAD_REF=""
  expect "[$home] --check-release counts a new convention heading as a bump" 0 "for the 1 plugin(s) it bumps" "$f" --check-release main
  git_test_config "$f" checkout -q main
  fragment "$f" demo late-z-fedcba98 patch
  commit "$f" late
  git_test_config "$f" checkout -q release/plugins
  expect "[$home] --check-release passes a convention fragment that landed after the cut" 0 "for the 1 plugin(s) it bumps" "$f" --check-release main
  rm -rf "$f"
done

base_fixture f alpha
expect "no arguments exits 2" 2 "usage" "$f"
rm -rf "$f"

bot_commit() (
  export GIT_AUTHOR_NAME="$3" GIT_AUTHOR_EMAIL="$4"
  export GIT_COMMITTER_NAME=GitHub GIT_COMMITTER_EMAIL=noreply@github.com
  commit "$1" "$2"
)
dependabot_commit() { bot_commit "$1" "$2" 'dependabot[bot]' '49699333+dependabot[bot]@users.noreply.github.com'; }
run_dependabot() {
  local out rc
  out="$(cd "$f" && PATH="$f/.git/stub:$PATH" GH_ANSWER="$5" GH_RC="$6" CHANGELOG_PR_AUTHOR="$4" \
    GITHUB_REPOSITORY=melodic-software/claude-code-plugins bash scripts/check-changelog-fragments.sh --check-required main 2>&1)"
  rc=$?
  if ((rc == $2)) && [[ "$out" == *"$3"* ]]; then ok "$1"; else fail "$1: want rc=$2 and '$3', got rc=$rc: $out"; fi
}
base_fixture f alpha
mkdir -p "$f/.git/stub"
# shellcheck disable=SC2016  # the stub expands these when it runs
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$GH_ANSWER"\nexit "${GH_RC:-0}"\n' >"$f/.git/stub/gh"
chmod +x "$f/.git/stub/gh"
git_test_config "$f" checkout -qb dependabot/npm
printf 'v2\n' >"$f/plugins/alpha/skills/a.md"
dependabot_commit "$f" "build(deps): bump zod"
run_dependabot "--check-required exempts a pull request of verified Dependabot commits" 0 "Dependabot-only change to plugins/alpha/" 'dependabot[bot]' true 0
run_dependabot "--check-required does not exempt a pull request another author opened" 1 "MISSING FRAGMENT" kyle-sexton true 0
run_dependabot "--check-required does not exempt a commit whose signature GitHub did not verify" 1 "no signature GitHub verified" 'dependabot[bot]' false 0
run_dependabot "--check-required does not exempt when the signature lookup fails, and advises a re-run" 1 "could not be checked: the git or GitHub API lookup failed" 'dependabot[bot]' true 1
dependabot_head="$(git -C "$f" rev-parse HEAD)"
git_test_config "$f" checkout -q main
git_test_config "$f" checkout -qb queue-dependabot
git_test_config "$f" merge -q --squash dependabot/npm
commit "$f" "build(deps): bump zod (#1)"
run_queue() {
  local out rc
  out="$(cd "$f" && PATH="$f/.git/stub:$PATH" GH_ANSWER=true CHANGELOG_PR_AUTHOR='dependabot[bot]' CHANGELOG_PR_HEAD="$4" \
    GITHUB_REPOSITORY=melodic-software/claude-code-plugins bash scripts/check-changelog-fragments.sh --check-required 'HEAD^1' 2>&1)"
  rc=$?
  if ((rc == $2)) && [[ "$out" == *"$3"* ]]; then ok "$1"; else fail "$1: want rc=$2 and '$3', got rc=$rc: $out"; fi
}
run_queue "--check-required exempts a queued Dependabot pull request by its own commits" 0 "Dependabot-only change to plugins/alpha/" "$dependabot_head"
run_queue "--check-required does not exempt a queue squash commit read as the pull request" 1 "MISSING FRAGMENT" ""
git_test_config "$f" checkout -q dependabot/npm
printf 'v4\n' >"$f/plugins/alpha/skills/a.md"
commit "$f" "a commit pushed onto the queued Dependabot branch"
foreign_head="$(git -C "$f" rev-parse HEAD)"
git_test_config "$f" checkout -q queue-dependabot
run_queue "--check-required does not exempt a queued pull request carrying another author's commit" 1 "MISSING FRAGMENT" "$foreign_head"
git_test_config "$f" checkout -q dependabot/npm
git_test_config "$f" reset -q --hard "$dependabot_head"
out="$(cd "$f" && PATH="$f/.git/stub:$PATH" GH_ANSWER=true CHANGELOG_PR_AUTHOR='dependabot[bot]' \
  env -u GITHUB_REPOSITORY bash scripts/check-changelog-fragments.sh --check-required main 2>&1)"
if [[ $? -eq 1 && "$out" == *"MISSING FRAGMENT"* ]]; then
  ok "--check-required does not exempt without GITHUB_REPOSITORY to look the signature up"
else
  fail "no GITHUB_REPOSITORY: $out"
fi
printf 'v3\n' >"$f/plugins/alpha/skills/a.md"
commit "$f" "a commit pushed onto the Dependabot branch"
run_dependabot "--check-required does not exempt a Dependabot pull request carrying another author's commit" 1 "MISSING FRAGMENT" 'dependabot[bot]' true 0
rm -rf "$f"

base_fixture f alpha
mkdir -p "$f/.git/stub"
# shellcheck disable=SC2016  # the stub expands these when it runs
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$GH_ANSWER"\nexit "${GH_RC:-0}"\n' >"$f/.git/stub/gh"
chmod +x "$f/.git/stub/gh"
git_test_config "$f" checkout -qb chore/standards-sync
printf 'v2\n' >"$f/plugins/alpha/skills/a.md"
bot_commit "$f" "chore: sync standards components" 'melodic-standards-sync[bot]' '300666570+melodic-standards-sync[bot]@users.noreply.github.com'
run_dependabot "--check-required exempts a pull request of verified standards-sync commits" 0 "Standards-sync-only change to plugins/alpha/" 'melodic-standards-sync[bot]' true 0
run_dependabot "--check-required does not exempt standards-sync commits in a pull request another author opened" 1 "MISSING FRAGMENT" kyle-sexton true 0
run_dependabot "--check-required does not exempt a standards-sync commit whose signature GitHub did not verify" 1 "MISSING FRAGMENT" 'melodic-standards-sync[bot]' false 0
run_dependabot "--check-required does not exempt Dependabot's login on standards-sync commits" 1 "MISSING FRAGMENT" 'dependabot[bot]' true 0
printf 'v3\n' >"$f/plugins/alpha/skills/a.md"
commit "$f" "a commit pushed onto the standards-sync branch"
run_dependabot "--check-required does not exempt a standards-sync pull request carrying another author's commit" 1 "MISSING FRAGMENT" 'melodic-standards-sync[bot]' true 0
rm -rf "$f"

base_fixture f alpha
mkdir -p "$f/.git/stub"
# shellcheck disable=SC2016  # the stub expands these when it runs
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$GH_ANSWER"\nexit "${GH_RC:-0}"\n' >"$f/.git/stub/gh"
chmod +x "$f/.git/stub/gh"
git_test_config "$f" checkout -qb dependabot/npm
printf 'v2\n' >"$f/plugins/alpha/skills/a.md"
dependabot_commit "$f" "build(deps): bump zod"
printf '\n## [1.0.1] - 2026-10-09\n' >>"$f/plugins/beta/CHANGELOG.md"
GIT_AUTHOR_NAME='github-actions[bot]' GIT_AUTHOR_EMAIL='41898282+github-actions[bot]@users.noreply.github.com' \
  GIT_COMMITTER_NAME=GitHub GIT_COMMITTER_EMAIL=noreply@github.com commit "$f" "chore(plugins): release bump for Dependabot update [dependabot skip]"
run_dependabot "--check-required does not exempt a Dependabot pull request carrying a github-actions[bot] commit" 1 "MISSING FRAGMENT" 'dependabot[bot]' true 0
rm -rf "$f"

base_fixture f alpha
mkdir -p "$f/.git/stub" "$f/lib/cdn-pins"
# shellcheck disable=SC2016  # the stub expands these when it runs
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$GH_ANSWER"\nexit "${GH_RC:-0}"\n' >"$f/.git/stub/gh"
chmod +x "$f/.git/stub/gh"
git_test_config "$f" checkout -qb dependabot/npm
printf '{"mermaid":"12.4.0"}\n' >"$f/lib/cdn-pins/package.json"
dependabot_commit "$f" "chore(deps): bump mermaid in /lib/cdn-pins"
dependabot_head="$(git -C "$f" rev-parse HEAD)"
lane_sync() {
  git_test_config "$f" checkout -q -B dependabot/npm "$dependabot_head"
  printf 'mermaid 12.4.0\n' >"$f/plugins/alpha/skills/a.md"
  if [[ "$1" == web ]]; then
    bot_commit "$f" "$2" 'melodic-automation-lanes[bot]' '337595936+melodic-automation-lanes[bot]@users.noreply.github.com'
  else
    GIT_AUTHOR_NAME='melodic-automation-lanes[bot]' GIT_AUTHOR_EMAIL='337595936+melodic-automation-lanes[bot]@users.noreply.github.com' commit "$f" "$2"
  fi
}
sync_message=$'Sync the CDN pins to the bumped manifest [dependabot skip]\n\nLane-Activity: pr-unblock/review-dependency'
lane_sync web "$sync_message"
run_dependabot "--check-required exempts a Dependabot pull request carrying the dependency lane's verified pin sync" 0 "Dependabot-only change to plugins/alpha/" 'dependabot[bot]' true 0
run_dependabot "--check-required does not exempt the dependency lane's pin sync when GitHub did not verify its signature" 1 "no signature GitHub verified" 'dependabot[bot]' false 0
run_dependabot "--check-required does not exempt the dependency lane's pin sync on a pull request another author opened" 1 "MISSING FRAGMENT" kyle-sexton true 0
run_dependabot "--check-required does not exempt the dependency lane's pin sync on a standards-sync pull request" 1 "MISSING FRAGMENT" 'melodic-standards-sync[bot]' true 0
lane_sync web $'Fix the failing check\n\nLane-Activity: pr-unblock/fix-ci'
run_dependabot "--check-required does not exempt a lanes App commit from another lane activity on a Dependabot pull request" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0
lane_sync web 'Sync the CDN pins to the bumped manifest [dependabot skip]'
run_dependabot "--check-required does not exempt a lanes App commit with no Lane-Activity trailer on a Dependabot pull request" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0
lane_sync local "$sync_message"
run_dependabot "--check-required does not exempt a pin sync carrying the lanes App's name that GitHub did not commit" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0
rm -rf "$f"

base_fixture f alpha
mkdir -p "$f/.git/stub" "$f/lib/media-render" "$f/plugins/alpha/scripts"
printf 'playwright==1.65.1\n' >"$f/lib/media-render/requirements.in"
printf 'playwright==1.65.1\n' >"$f/lib/media-render/requirements.txt"
printf 'playwright==1.65.1\n' >"$f/plugins/alpha/requirements.in"
printf 'playwright==1.65.1\n' >"$f/plugins/alpha/requirements.txt"
printf '{"name":"alpha","dependencies":{"zod":"1.0.0"}}\n' >"$f/plugins/alpha/package.json"
printf '{"lockfileVersion":3}\n' >"$f/plugins/alpha/package-lock.json"
printf 'print(1)\n' >"$f/plugins/alpha/scripts/render.py"
printf 'from setuptools import setup\n' >"$f/plugins/alpha/setup.py"
mkdir -p "$f/.github"
printf 'ruff==0.1.0\n' >"$f/.github/requirements-ci.txt"
commit "$f" "seed manifests and scripts"
cat >"$f/.git/stub/gh" <<'EOF'
#!/usr/bin/env bash
if [[ -n "${GH_UNVERIFIED_SHA:-}" && "$*" == *"$GH_UNVERIFIED_SHA"* ]]; then
  printf 'false\n'
  exit 0
fi
printf '%s\n' "$GH_ANSWER"
exit "${GH_RC:-0}"
EOF
chmod +x "$f/.git/stub/gh"
lanes_web_commit() {
  bot_commit "$f" "$1" 'melodic-automation-lanes[bot]' '337595936+melodic-automation-lanes[bot]@users.noreply.github.com'
}
git_test_config "$f" checkout -qb dependabot/pip
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.in"
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.txt"
dependabot_commit "$f" "build(deps): bump playwright in /plugins/alpha"
run_dependabot "--check-required exempts a pure verified Dependabot manifest update" 0 "Dependabot-only change to plugins/alpha/" 'dependabot[bot]' true 0
git_test_config "$f" checkout -q -B dependabot/pip main
printf 'playwright==1.65.2\n' >"$f/lib/media-render/requirements.in"
printf 'playwright==1.65.2\n' >"$f/lib/media-render/requirements.txt"
dependabot_commit "$f" "build(deps): bump playwright in /lib/media-render"
dep_shared_head="$(git -C "$f" rev-parse HEAD)"

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.in"
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.txt"
lanes_web_commit "chore(deps): relock plugins/alpha to playwright 1.65.2 [dependabot skip]"
lockstep_head="$(git -C "$f" rev-parse HEAD)"
run_dependabot "--check-required exempts a Dependabot PR with a verified lanes lockstep requirements sync" 0 "Dependabot-only change to plugins/alpha/" 'dependabot[bot]' true 0
out="$(cd "$f" && PATH="$f/.git/stub:$PATH" GH_ANSWER=true GH_UNVERIFIED_SHA="$lockstep_head" \
  CHANGELOG_PR_AUTHOR='dependabot[bot]' GITHUB_REPOSITORY=melodic-software/claude-code-plugins \
  bash scripts/check-changelog-fragments.sh --check-required main 2>&1)"
if [[ $? -eq 1 && "$out" == *"no signature GitHub verified"* ]]; then
  ok "--check-required fails closed when the lanes lockstep commit itself is unverified"
else
  fail "unverified lanes lockstep commit: $out"
fi
run_dependabot "--check-required does not exempt a lanes lockstep commit on a PR another author opened" 1 "MISSING FRAGMENT" 'melodic-automation-lanes[bot]' true 0

git_test_config "$f" checkout -q main
git_test_config "$f" checkout -qb queue-lockstep
git_test_config "$f" merge -q --squash dependabot/pip
commit "$f" "build(deps): bump playwright (#22417)"
out="$(cd "$f" && PATH="$f/.git/stub:$PATH" GH_ANSWER=true CHANGELOG_PR_AUTHOR='dependabot[bot]' \
  CHANGELOG_PR_HEAD="$lockstep_head" GITHUB_REPOSITORY=melodic-software/claude-code-plugins \
  bash scripts/check-changelog-fragments.sh --check-required 'HEAD^1' 2>&1)"
if [[ $? -eq 0 && "$out" == *"Dependabot-only change to plugins/alpha/"* ]]; then
  ok "--check-required exempts a queued Dependabot PR carrying a verified lanes lockstep sync"
else
  fail "queued lockstep PR: $out"
fi

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.in"
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.txt"
lanes_web_commit $'fix(deps): sync plugins/alpha requirements [dependabot skip]\n\nLane-Activity: pr-unblock/fix-ci'
run_dependabot "--check-required exempts a verified lanes lockstep requirements sync regardless of Lane-Activity" 0 "Dependabot-only change to plugins/alpha/" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
printf '{"name":"alpha","dependencies":{"zod":"1.0.1"}}\n' >"$f/plugins/alpha/package.json"
printf '{"lockfileVersion":3,"rev":2}\n' >"$f/plugins/alpha/package-lock.json"
lanes_web_commit "chore(deps): sync plugins/alpha npm lockfile [dependabot skip]"
run_dependabot "--check-required exempts a Dependabot PR with a verified lanes npm manifest/lockfile sync" 0 "Dependabot-only change to plugins/alpha/" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
printf 'print(2)\n' >"$f/plugins/alpha/scripts/render.py"
lanes_web_commit "fix(alpha): adapt render script"
run_dependabot "--check-required fails closed when a lanes commit touches non-manifest plugin code" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.txt"
printf 'print(2)\n' >"$f/plugins/alpha/scripts/render.py"
lanes_web_commit "chore(deps): relock and adapt render script"
run_dependabot "--check-required fails closed when a lanes commit mixes manifests with plugin code" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.txt"
printf 'ruff==0.2.0\n' >"$f/.github/requirements-ci.txt"
lanes_web_commit "chore(deps): sync requirements including .github"
run_dependabot "--check-required fails closed when a lanes manifest commit touches .github/" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.txt"
printf 'from setuptools import setup\nsetup()\n' >"$f/plugins/alpha/setup.py"
lanes_web_commit "chore(deps): edit setup.py alongside requirements"
run_dependabot "--check-required fails closed when a lanes commit touches setup.py" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
chmod +x "$f/plugins/alpha/requirements.txt"
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.txt"
lanes_web_commit "chore(deps): chmod +x requirements.txt"
run_dependabot "--check-required fails closed when a lanes manifest commit changes file mode to executable" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
rm -f "$f/plugins/alpha/requirements.txt"
ln -s requirements.in "$f/plugins/alpha/requirements.txt"
lanes_web_commit "chore(deps): replace requirements.txt with symlink"
run_dependabot "--check-required fails closed when a lanes manifest commit turns a manifest into a symlink" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements-extra.txt"
lanes_web_commit "chore(deps): add new requirements file"
run_dependabot "--check-required fails closed when a lanes manifest commit adds a new file instead of modifying" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
rm -f "$f/plugins/alpha/requirements.txt"
lanes_web_commit "chore(deps): delete requirements.txt"
run_dependabot "--check-required fails closed when a lanes manifest commit deletes a manifest" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.in"
GIT_AUTHOR_NAME='melodic-automation-lanes[bot]' GIT_AUTHOR_EMAIL='337595936+melodic-automation-lanes[bot]@users.noreply.github.com' \
  commit "$f" "chore(deps): local non-GitHub-committed lockstep"
run_dependabot "--check-required fails closed when a lanes lockstep commit was not committed by GitHub" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q -B dependabot/pip "$dep_shared_head"
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.in"
bot_commit "$f" "chore(deps): human lockstep" 'Kyle Sexton' '153232337+kyle-sexton@users.noreply.github.com'
run_dependabot "--check-required fails closed when another author pushes a lockstep manifest commit" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q -B dependabot/pip main
printf 'playwright==1.65.2\n' >"$f/plugins/alpha/requirements.in"
lanes_web_commit "chore(deps): lanes-only commit with no dependabot commit"
run_dependabot "--check-required fails closed when a Dependabot PR carries zero Dependabot commits" 1 "no commit by dependabot[bot]" 'dependabot[bot]' true 0

git_test_config "$f" checkout -q main
printf 'unrelated\n' >"$f/plugins/beta/skills/b.md"
commit "$f" "main moves on"
git_test_config "$f" checkout -q -B dependabot/pip "$lockstep_head"
GIT_AUTHOR_NAME='melodic-automation-lanes[bot]' GIT_AUTHOR_EMAIL='337595936+melodic-automation-lanes[bot]@users.noreply.github.com' \
  GIT_COMMITTER_NAME=GitHub GIT_COMMITTER_EMAIL=noreply@github.com \
  git_test_config "$f" merge -q --no-ff --no-edit main
run_dependabot "--check-required fails closed when the lanes App merges base into a Dependabot PR" 1 "not Dependabot's alone (commit" 'dependabot[bot]' true 0
rm -rf "$f"

base_fixture f alpha
mkdir -p "$f/.git/stub"
# shellcheck disable=SC2016  # the stub expands these when it runs
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$GH_ANSWER"\nexit "${GH_RC:-0}"\n' >"$f/.git/stub/gh"
chmod +x "$f/.git/stub/gh"
git_test_config "$f" checkout -qb dependabot/npm
printf 'v2\n' >"$f/plugins/alpha/skills/a.md"
dependabot_commit "$f" "build(deps): bump zod"
git_test_config "$f" checkout -q main
printf 'v1\n' >"$f/plugins/beta/skills/b.md"
commit "$f" "an unrelated change on main"
git_test_config "$f" checkout -q dependabot/npm
GIT_AUTHOR_NAME='Kyle Sexton' GIT_AUTHOR_EMAIL='153232337+kyle-sexton@users.noreply.github.com' \
  GIT_COMMITTER_NAME=GitHub GIT_COMMITTER_EMAIL=noreply@github.com \
  git_test_config "$f" merge -q --no-ff --no-edit main
merge_sha="$(git -C "$f" rev-parse --short=12 HEAD)"
out="$(cd "$f" && PATH="$f/.git/stub:$PATH" GH_ANSWER=true CHANGELOG_PR_AUTHOR='dependabot[bot]' \
  GITHUB_REPOSITORY=melodic-software/claude-code-plugins bash scripts/check-changelog-fragments.sh --check-required main 2>&1)"
rc=$?
if ((rc == 1)) && [[ "$out" == *"MISSING FRAGMENT"* && "$out" == *"commit $merge_sha by Kyle Sexton"* &&
  "$out" == *"@dependabot recreate"* && "$out" != *"new-changelog-fragment.sh"* ]]; then
  ok "--check-required names a base merge on a Dependabot pull request and points at @dependabot recreate"
else
  fail "base merge on a Dependabot head: want rc=1, the merge named and @dependabot recreate, got rc=$rc: $out"
fi
rm -rf "$f"

base_fixture f alpha
mkdir -p "$f/.git/stub" "$f/.github/actions/log-api-budget" "$f/.git/runner"
cp "$SELF_DIR/../.github/actions/log-api-budget/api-budget.bash" "$f/.github/actions/log-api-budget/"
commit "$f" "api-budget library"
api_budget_library::export "$f/.git" || exit 1
cat >"$f/.git/stub/gh" <<'EOF'
#!/usr/bin/env bash
[[ -z "${GH_DEBUG:-}" ]] || echo "* Request to https://api.github.com/repos/x" >&2
if [[ " $* " == *" -i "* ]]; then
  printf 'HTTP/2.0 %s\r\nX-Ratelimit-Limit: 5000\r\nX-Ratelimit-Remaining: 4990\r\nX-Ratelimit-Used: 10\r\nX-Ratelimit-Reset: 1900000000\r\nX-Ratelimit-Resource: core\r\n\r\n' "$GH_STATUS"
fi
printf '%s\n' "$GH_ANSWER"
exit "${GH_RC:-0}"
EOF
chmod +x "$f/.git/stub/gh"
git_test_config "$f" checkout -qb dependabot/npm
printf 'v2\n' >"$f/plugins/alpha/skills/a.md"
dependabot_commit "$f" "build(deps): bump zod"
run_wrapped() {
  local out rc reading
  rm -rf "$f/.git/runner/api-budget"
  out="$(cd "$f" && PATH="$f/.git/stub:$PATH" GH_ANSWER=true GH_STATUS="$4" GH_RC="$5" RUNNER_TEMP="$f/.git/runner" \
    CHANGELOG_PR_AUTHOR='dependabot[bot]' GITHUB_REPOSITORY=melodic-software/claude-code-plugins \
    bash scripts/check-changelog-fragments.sh --check-required main 2>&1)"
  rc=$?
  reading="$(cat "$f/.git/runner/api-budget/github-token" 2>/dev/null)"
  if ((rc == $2)) && [[ "$out" == *"$3"* && "$reading" == "$6" ]]; then ok "$1"; else
    fail "$1: want rc=$2, '$3' and reading '$6', got rc=$rc, reading '$reading': $out"
  fi
}
run_wrapped "--check-required exempts verified Dependabot commits through the gh wrapper and records its reading" 0 \
  "Dependabot-only change to plugins/alpha/" '200 OK' 0 "200 5000 4990 10 1900000000 core repos/{repo}/commits/{sha}"
run_wrapped "--check-required does not exempt when the wrapped signature lookup fails" 1 \
  "MISSING FRAGMENT" '404 Not Found' 1 "404 5000 4990 10 1900000000 core repos/{repo}/commits/{sha}"
rm -rf "$f"

base_fixture f alpha
expect "-h prints usage and exits 0" 0 "usage:" "$f" -h
expect "--help prints usage and exits 0" 0 "--check-required <base-ref>" "$f" --help
expect "--check-required without a ref exits 2" 2 "usage" "$f" --check-required
expect "an unresolvable base ref exits 2" 2 "not a resolvable commit" "$f" --check-release no-such-ref
rm -rf "$f"

test_harness::report
