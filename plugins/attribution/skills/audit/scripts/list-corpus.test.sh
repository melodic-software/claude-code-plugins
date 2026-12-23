#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIST_CORPUS="$SCRIPT_DIR/list-corpus.sh"
TEST_TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TEST_TMPDIR"' EXIT

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed (this suite reads the script's JSON product)" >&2
  exit 0
fi
if ! command -v git >/dev/null 2>&1; then
  echo "SKIP: git not installed (the corpus is the tracked-file set)" >&2
  exit 0
fi

export HOME="$TEST_TMPDIR/home"
mkdir -p "$HOME"

# shellcheck source=plugins/attribution/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

REPO="$TEST_TMPDIR/repo"
mkdir -p "$REPO"/{docs/guides,plugins/demo/skills/audit/vendor,legacy}
mkdir -p "$REPO/plugins/demo/skills/audit/evals/fixtures/golden/case-1"

write_file() {
  mkdir -p "$(dirname "$1")"
  printf '%s\n' "$2" >"$1"
}

write_file "$REPO/README.md" "# Demo repo"
write_file "$REPO/docs/guide.md" "# Guide"
write_file "$REPO/docs/guides/notes.md" "# Notes"
write_file "$REPO/docs/plain.txt" "not markdown"
write_file "$REPO/plugins/demo/skills/audit/vendor/upstream.md" "# Vendored upstream page"
write_file "$REPO/plugins/demo/skills/audit/evals/fixtures/golden/case-1/case.md" "# Planted copy"
write_file "$REPO/legacy/old.md" "# Legacy"
write_file "$REPO/CHANGELOG.md" "# Changelog"
write_file "$REPO/plugins/demo/CHANGELOG.md" "# Demo changelog"
write_file "$REPO/plugins/demo/evals/basic/prompt.md" "# Eval prompt"

git -C "$REPO" init -q
git -C "$REPO" config user.email "test@example.com"
git -C "$REPO" config user.name "Test"
git -C "$REPO" add -A
git -C "$REPO" commit -qm "fixture corpus"

write_file "$REPO/docs/untracked.md" "# Untracked"

ATTR_REPO="$TEST_TMPDIR/attr-repo"
mkdir -p "$ATTR_REPO/third-party"
write_file "$ATTR_REPO/.gitattributes" "third-party/** linguist-vendored"
write_file "$ATTR_REPO/kept.md" "# Kept"
write_file "$ATTR_REPO/third-party/copied.md" "# Copied upstream"
git -C "$ATTR_REPO" init -q
git -C "$ATTR_REPO" config user.email "test@example.com"
git -C "$ATTR_REPO" config user.name "Test"
git -C "$ATTR_REPO" add -A
git -C "$ATTR_REPO" commit -qm "attr fixture"

CFG_DIR="$REPO/docs/conventions"
mkdir -p "$CFG_DIR"

run_default() {
  local noconfig="$TEST_TMPDIR/noconfig"
  mkdir -p "$noconfig"
  (cd "$REPO" && CLAUDE_PROJECT_DIR="$noconfig" bash "$LIST_CORPUS" "$@")
}

OUT="$(bash "$LIST_CORPUS" --help 2>&1)"
assert_exit "--help exits 0" "$?" "0"
assert_contains "--help names the script" "$OUT" "list-corpus.sh"

bash "$LIST_CORPUS" --nope >/dev/null 2>&1
assert_exit "unknown argument exits 2" "$?" "2"

OUT="$(run_default 2>/dev/null)"
assert_exit "clean run exits 0" "$?" "0"

echo "$OUT" | jq -e . >/dev/null 2>&1
assert_exit "stdout is valid JSON" "$?" "0"

FILES="$(echo "$OUT" | jq -r '.files[]')"
assert_contains "tracked markdown at the root is listed" "$FILES" "README.md"
assert_contains "tracked markdown in a subdirectory is listed" "$FILES" "docs/guide.md"
assert_contains "tracked markdown nested deeper is listed" "$FILES" "docs/guides/notes.md"
assert_not_contains "untracked markdown is not listed" "$FILES" "docs/untracked.md"
assert_not_contains "tracked non-markdown is not listed" "$FILES" "docs/plain.txt"

assert_eq "paths are repo-relative" \
  "$(echo "$OUT" | jq -r '[.files[] | select(startswith("/"))] | length')" "0"

assert_not_contains "a vendored tree is not listed" "$FILES" "vendor/upstream.md"
assert_eq "the vendored file is declined once" \
  "$(echo "$OUT" | jq -r '[.declined[] | select(.path_pattern | test("vendor")) | .count] | add')" "1"
assert_contains "the vendor decline states a reason" \
  "$(echo "$OUT" | jq -r '.declined[] | select(.path_pattern | test("vendor")) | .reason')" "vendored"

ATTR_OUT="$(cd "$ATTR_REPO" && CLAUDE_PROJECT_DIR="$TEST_TMPDIR/noconfig" bash "$LIST_CORPUS" 2>/dev/null)"
assert_contains "a non-vendored file in the attr repo is listed" \
  "$(echo "$ATTR_OUT" | jq -r '.files[]')" "kept.md"
assert_not_contains "a linguist-vendored path is not listed" \
  "$(echo "$ATTR_OUT" | jq -r '.files[]')" "third-party/copied.md"
assert_contains "the linguist-vendored decline names the attribute" \
  "$(echo "$ATTR_OUT" | jq -r '.declined[].reason')" "linguist-vendored"

FIXTURE="plugins/demo/skills/audit/evals/fixtures/golden/case-1/case.md"
assert_not_contains "a fixture file is declined by default" "$FILES" "$FIXTURE"
assert_eq "the default decline names its glob and the bundled default" \
  "$(echo "$OUT" | jq -r '.declined[] | select(.path_pattern == "**/fixtures/**") | "\(.count) \(.reason)"')" \
  "1 excluded_paths (bundled default: test-fixture tree)"
assert_contains "a directory target inside the fixture tree lists it" \
  "$(run_default plugins/demo/skills/audit/evals/fixtures 2>/dev/null | jq -r '.files[]')" "$FIXTURE"
assert_contains "a directory target above the fixture tree declines it" \
  "$(run_default plugins/demo 2>/dev/null | jq -r '.declined[].path_pattern')" "**/fixtures/**"
assert_eq "a named fixture file is listed" \
  "$(run_default "$FIXTURE" 2>/dev/null | jq -r '.files[0]')" "$FIXTURE"
printf '%s\n' "$FIXTURE" >"$TEST_TMPDIR/fixture-paths.txt"
assert_eq "a --paths-file fixture entry is listed" \
  "$(run_default --paths-file "$TEST_TMPDIR/fixture-paths.txt" 2>/dev/null | jq -r '.files[0]')" "$FIXTURE"

EVAL_PROMPT="plugins/demo/evals/basic/prompt.md"
assert_not_contains "an evals file is declined by default" "$FILES" "$EVAL_PROMPT"
assert_eq "the evals default decline names its glob and the bundled default" \
  "$(echo "$OUT" | jq -r '.declined[] | select(.path_pattern == "**/evals/**") | "\(.count) \(.reason)"')" \
  "1 excluded_paths (bundled default: eval tree)"
assert_not_contains "a nested CHANGELOG.md is declined by default" "$FILES" "plugins/demo/CHANGELOG.md"
assert_eq "the CHANGELOG default decline counts both files" \
  "$(echo "$OUT" | jq -r '.declined[] | select(.path_pattern == "**/CHANGELOG.md") | .count')" "2"
assert_eq "a root CHANGELOG.md is not listed" \
  "$(echo "$OUT" | jq -r '[.files[] | select(. == "CHANGELOG.md")] | length')" "0"
assert_eq "a named CHANGELOG.md file is listed" \
  "$(run_default plugins/demo/CHANGELOG.md 2>/dev/null | jq -r '.files[0]')" "plugins/demo/CHANGELOG.md"

assert_eq "considered equals included plus declined" \
  "$(echo "$OUT" | jq -r '.counts.considered == (.counts.included + .counts.declined)')" "true"
assert_eq "included matches the files array length" \
  "$(echo "$OUT" | jq -r '.counts.included == (.files | length)')" "true"
assert_eq "declined matches the declined counts" \
  "$(echo "$OUT" | jq -r '.counts.declined == ([.declined[].count] | add // 0)')" "true"

printf '%s\n' 'excluded_paths:' '  - legacy/**' >"$CFG_DIR/attribution.yaml"
TEAM_OUT="$(cd "$REPO" && CLAUDE_PROJECT_DIR="$REPO" bash "$LIST_CORPUS" 2>/dev/null)"
assert_not_contains "a team-config exclusion drops the path" \
  "$(echo "$TEAM_OUT" | jq -r '.files[]')" "legacy/old.md"
assert_contains "a config exclusion replaces the evals default" \
  "$(echo "$TEAM_OUT" | jq -r '.files[]')" "plugins/demo/evals/basic/prompt.md"
assert_contains "a config exclusion replaces the CHANGELOG default" \
  "$(echo "$TEAM_OUT" | jq -r '.files[]')" "plugins/demo/CHANGELOG.md"
assert_contains "the config decline names the config layer" \
  "$(echo "$TEAM_OUT" | jq -r '.declined[] | select(.path_pattern == "legacy/**") | .reason')" "excluded_paths"
assert_eq "the config decline carries its own pattern" \
  "$(echo "$TEAM_OUT" | jq -r '.declined[] | select(.path_pattern == "legacy/**") | .count')" "1"

printf '%s\n' 'excluded_paths:' '  - "docs/g?ide.md"' '  - "docs/guides/[!x]otes.md"' >"$CFG_DIR/attribution.yaml"
GLOB_OUT="$(cd "$REPO" && CLAUDE_PROJECT_DIR="$REPO" bash "$LIST_CORPUS" 2>/dev/null)"
assert_eq "a ? and a negated class in a config glob both match" \
  "$(echo "$GLOB_OUT" | jq -r '[.declined[] | select(.reason | test("config")) | .count] | add')" "2"

printf '%s\n' 'excluded_paths:' '  - "**/evals/fixtures/golden/**"' >"$CFG_DIR/attribution.yaml"
FIX_OUT="$(cd "$REPO" && CLAUDE_PROJECT_DIR="$REPO" bash "$LIST_CORPUS" 2>/dev/null)"
assert_not_contains "the fixture tree declines under a config entry" \
  "$(echo "$FIX_OUT" | jq -r '.files[]')" "evals/fixtures/golden/case-1/case.md"
assert_contains "legacy returns once the config no longer excludes it" \
  "$(echo "$FIX_OUT" | jq -r '.files[]')" "legacy/old.md"

printf '%s\n' 'excluded_paths:' '  - docs/**' >"$CFG_DIR/attribution.local.yaml"
OVERRIDE_OUT="$(cd "$REPO" && CLAUDE_PROJECT_DIR="$REPO" bash "$LIST_CORPUS" 2>/dev/null)"
assert_not_contains "the personal override's exclusion applies" \
  "$(echo "$OVERRIDE_OUT" | jq -r '.files[]')" "docs/guide.md"
assert_contains "the personal override replaces the team value per key" \
  "$(echo "$OVERRIDE_OUT" | jq -r '.files[]')" "evals/fixtures/golden/case-1/case.md"
printf '%s\n' 'excluded_paths:' '  - docs/**' >"$CFG_DIR/attribution.yaml"
printf '%s\n' 'excluded_paths: []' >"$CFG_DIR/attribution.local.yaml"
CLEAR_OUT="$(cd "$REPO" && CLAUDE_PROJECT_DIR="$REPO" bash "$LIST_CORPUS" 2>/dev/null)"
assert_contains "an explicit empty personal override clears an inherited exclusion" \
  "$(echo "$CLEAR_OUT" | jq -r '.files[]')" "docs/guide.md"
assert_eq "clearing leaves only the built-in carve-outs declined" \
  "$(echo "$CLEAR_OUT" | jq -r '[.declined[] | select(.reason | test("excluded_paths"))] | length')" "0"
assert_contains "an explicit empty list lifts the default, so the fixtures report" \
  "$(echo "$CLEAR_OUT" | jq -r '.files[]')" "$FIXTURE"
rm -f "$CFG_DIR/attribution.local.yaml" "$CFG_DIR/attribution.yaml"

CONV="$CFG_DIR"
OLD_JSON="$REPO/.claude/attribution.json"
mkdir -p "$REPO/.claude"
printf '%s\n' '{"excluded_paths":["docs/**"]}' >"$OLD_JSON"
printf '%s\n' 'excluded_paths:' '  - legacy/**' >"$CONV/attribution.yaml"
YAML_OUT="$(cd "$REPO" && CLAUDE_PROJECT_DIR="$REPO" bash "$LIST_CORPUS" 2>/dev/null)"
assert_not_contains "a YAML team exclusion drops the path" \
  "$(echo "$YAML_OUT" | jq -r '.files[]')" "legacy/old.md"
assert_contains "the old JSON team file is not read" \
  "$(echo "$YAML_OUT" | jq -r '.files[]')" "docs/guide.md"
YAML_SC="$(cd "$REPO" && CLAUDE_PROJECT_DIR="$REPO" bash "$LIST_CORPUS" --show-config 2>&1)"
assert_contains "--show-config attributes the exclusions to the YAML layer" \
  "$YAML_SC" "excluded_paths=legacy/** (from $CONV/attribution.yaml)"
assert_not_contains "--show-config does not list the old JSON team file" \
  "$YAML_SC" "$OLD_JSON"
printf '%s\n' 'excluded_paths: []' >"$CONV/attribution.local.yaml"
YAML_CLEAR="$(cd "$REPO" && CLAUDE_PROJECT_DIR="$REPO" bash "$LIST_CORPUS" 2>/dev/null)"
assert_contains "an empty YAML personal override list clears the team exclusion" \
  "$(echo "$YAML_CLEAR" | jq -r '.files[]')" "legacy/old.md"
rm -f "$CONV/attribution.yaml" "$CONV/attribution.local.yaml" "$OLD_JSON"

mkdir -p "$HOME/.claude"
printf '%s\n' '{"excluded_paths":["README.md"]}' >"$HOME/.claude/attribution.json"
USER_OUT="$(cd "$REPO" && CLAUDE_PROJECT_DIR="$TEST_TMPDIR/noconfig" bash "$LIST_CORPUS" 2>/dev/null)"
assert_contains "the old user-global JSON file is not read" \
  "$(echo "$USER_OUT" | jq -r '.files[]')" "README.md"

HOME_SC="$(cd "$HOME" && CLAUDE_PROJECT_DIR="$HOME" bash "$LIST_CORPUS" --show-config 2>&1)"
assert_not_contains "home root: the old user-global file is not listed" \
  "$HOME_SC" "$HOME/.claude/attribution.json"
NONREPO="$TEST_TMPDIR/nonrepo-cfg"
mkdir -p "$NONREPO/docs/conventions"
printf '%s\n' 'excluded_paths:' '  - docs/**' >"$NONREPO/docs/conventions/attribution.yaml"
NONREPO_SC="$(cd "$NONREPO" && CLAUDE_PROJECT_DIR="$NONREPO" bash "$LIST_CORPUS" --show-config 2>&1)"
assert_not_contains "a non-repo root: its team file is not a layer" \
  "$NONREPO_SC" "$NONREPO/docs/conventions/attribution.yaml"
rm -f "$HOME/.claude/attribution.json"

OUT_SC="$(run_default --show-config 2>&1)"
assert_exit "--show-config exits 0" "$?" "0"
assert_contains "--show-config reports no layers when none exist" "$OUT_SC" "bundled defaults"

printf '%s\n' 'excluded_paths:' '  - legacy/**' >"$CFG_DIR/attribution.yaml"
OUT_SC="$(cd "$REPO" && CLAUDE_PROJECT_DIR="$REPO" bash "$LIST_CORPUS" --show-config 2>&1)"
assert_contains "--show-config names the team layer" "$OUT_SC" "$CFG_DIR/attribution.yaml"
assert_contains "--show-config prints the effective exclusions" "$OUT_SC" "legacy/**"
rm -f "$CFG_DIR/attribution.yaml"

ALONE="$TEST_TMPDIR/alone"
mkdir -p "$ALONE"
cp "$LIST_CORPUS" "$ALONE/list-corpus.sh"
OUT_NL="$(bash "$ALONE/list-corpus.sh" --show-config 2>/dev/null)"
assert_exit "--show-config without lib.sh exits 0" "$?" "0"
assert_eq "--show-config without lib.sh prints the unavailable marker" "$OUT_NL" "detector unavailable"
ERR_NL="$(bash "$ALONE/list-corpus.sh" 2>&1 >/dev/null)"
assert_exit "a real run without lib.sh exits 2" "$?" "2"
assert_contains "a real run without lib.sh explains itself on stderr" "$ERR_NL" "cannot read"

DIR_OUT="$(run_default docs 2>/dev/null)"
DIR_FILES="$(echo "$DIR_OUT" | jq -r '.files[]')"
assert_contains "a directory target lists its markdown" "$DIR_FILES" "docs/guide.md"
assert_not_contains "a directory target excludes siblings" "$DIR_FILES" "README.md"

FILE_OUT="$(run_default docs/guide.md 2>/dev/null)"
assert_eq "a file target lists exactly that file" \
  "$(echo "$FILE_OUT" | jq -r '.files | length')" "1"
assert_eq "a file target names the file" \
  "$(echo "$FILE_OUT" | jq -r '.files[0]')" "docs/guide.md"

run_default no/such/path >/dev/null 2>&1
assert_exit "a nonexistent target exits 2" "$?" "2"

BASE_FILES="$(run_default 2>/dev/null | jq -r '.counts.included')"
assert_eq "a '.' target scans the whole repository" \
  "$(run_default . 2>/dev/null | jq -r '.counts.included')" "$BASE_FILES"
assert_eq "a './' target scans the whole repository" \
  "$(run_default ./ 2>/dev/null | jq -r '.counts.included')" "$BASE_FILES"
assert_eq "an absolute repo-root target scans the whole repository" \
  "$(run_default "$REPO" 2>/dev/null | jq -r '.counts.included')" "$BASE_FILES"

NEWLINE_TARGET="docs/newline.md"$'\n'
write_file "$REPO/$NEWLINE_TARGET" "# Newline"
assert_contains "a target name ending in a newline declines under the name without it" \
  "$(run_default "$NEWLINE_TARGET" 2>/dev/null)" \
  '{"path_pattern": "docs/newline.md", "count": 1, "reason": "path does not exist"}'
rm -f "$REPO/$NEWLINE_TARGET"

PATHS="$TEST_TMPDIR/paths.txt"
printf '%s\n' "docs/guide.md" "docs/guides/notes.md" >"$PATHS"
PF_OUT="$(run_default --paths-file "$PATHS" 2>/dev/null)"
assert_eq "--paths-file lists exactly its entries" \
  "$(echo "$PF_OUT" | jq -r '.files | length')" "2"
assert_contains "--paths-file keeps the listed file" \
  "$(echo "$PF_OUT" | jq -r '.files[]')" "docs/guides/notes.md"

printf '%s\n' "plugins/demo/skills/audit/vendor/upstream.md" >"$PATHS"
PF_OUT="$(run_default --paths-file "$PATHS" 2>/dev/null)"
assert_eq "--paths-file still applies the carve-outs" \
  "$(echo "$PF_OUT" | jq -r '.files | length')" "0"
assert_eq "the carved-out entry is declined, not dropped" \
  "$(echo "$PF_OUT" | jq -r '.counts.declined')" "1"

printf '%s\n' "docs/plain.txt" >"$PATHS"
PF_OUT="$(run_default --paths-file "$PATHS" 2>/dev/null)"
assert_contains "a non-markdown entry declines with a reason" \
  "$(echo "$PF_OUT" | jq -r '.declined[].reason')" "not markdown"

printf '%s\n' "docs/missing.md" >"$PATHS"
PF_OUT="$(run_default --paths-file "$PATHS" 2>/dev/null)"
assert_contains "a missing entry declines with a reason" \
  "$(echo "$PF_OUT" | jq -r '.declined[].reason')" "does not exist"

printf '%s\n' "docs/guide.md" "$REPO/docs/guide.md" "docs//guides/notes.md" "docs/absent.md" \
  "README.md" "no-such-dir/a.md" "no-such-dir/b.md" "$ATTR_REPO/kept.md" >"$PATHS"
PF_OUT="$(run_default --paths-file "$PATHS" 2>/dev/null)"
assert_eq "entries that share a directory each resolve to their own repo path" \
  "$(echo "$PF_OUT" | jq -c '.files | sort')" '["README.md","docs/guide.md","docs/guide.md","docs/guides/notes.md"]'
assert_eq "entries git cannot place under the root decline under the names they were given" \
  "$(echo "$PF_OUT" | jq -c '[.declined[].path_pattern] | sort')" \
  "$(jq -nc --arg other "$ATTR_REPO/kept.md" '[$other, "docs/absent.md", "no-such-dir/a.md", "no-such-dir/b.md"] | sort')"

printf '%s\n' "no-such-dir/README.md" >"$PATHS"
PF_OUT="$(run_default --paths-file "$PATHS" 2>/dev/null)"
assert_eq "an entry under a missing directory lists nothing" \
  "$(echo "$PF_OUT" | jq -r '.files | length')" "0"
assert_contains "and it declines under the name it was given" \
  "$(echo "$PF_OUT" | jq -r '.declined[].path_pattern')" "no-such-dir/README.md"

run_default --paths-file "$TEST_TMPDIR/absent.txt" >/dev/null 2>&1
assert_exit "an unreadable --paths-file exits 2" "$?" "2"

REPO_OUT="$(cd "$TEST_TMPDIR" && CLAUDE_PROJECT_DIR="$TEST_TMPDIR/noconfig" bash "$LIST_CORPUS" --repo "$REPO" 2>/dev/null)"
assert_exit "--repo from outside the repository exits 0" "$?" "0"
assert_eq "--repo roots the corpus at that directory" "$(echo "$REPO_OUT" | jq -r '.root')" "$REPO"
assert_eq "--repo scans the same files as a run from inside it" \
  "$(echo "$REPO_OUT" | jq -c '.files')" "$(run_default 2>/dev/null | jq -c '.files')"
REPO_DIR_OUT="$(cd "$TEST_TMPDIR" && CLAUDE_PROJECT_DIR="$TEST_TMPDIR/noconfig" bash "$LIST_CORPUS" --repo "$REPO" docs 2>/dev/null)"
assert_contains "a target under --repo resolves against that directory" \
  "$(echo "$REPO_DIR_OUT" | jq -r '.files[]')" "docs/guide.md"
assert_not_contains "a target under --repo still scopes the scan" \
  "$(echo "$REPO_DIR_OUT" | jq -r '.files[]')" "README.md"
assert_eq "--repo on a subdirectory scopes the scan to it" \
  "$(cd "$TEST_TMPDIR" && CLAUDE_PROJECT_DIR="$TEST_TMPDIR/noconfig" bash "$LIST_CORPUS" --repo "$REPO/docs" 2>/dev/null | jq -c '.files')" \
  "$(echo "$REPO_DIR_OUT" | jq -c '.files')"
printf '%s\n' 'excluded_paths:' '  - legacy/**' >"$CFG_DIR/attribution.yaml"
assert_not_contains "--repo reads the config cascade of that repository" \
  "$(cd "$TEST_TMPDIR" && CLAUDE_PROJECT_DIR="$TEST_TMPDIR/noconfig" bash "$LIST_CORPUS" --repo "$REPO" 2>/dev/null | jq -r '.files[]')" \
  "legacy/old.md"
rm -f "$CFG_DIR/attribution.yaml"
printf '%s\n' "docs/guide.md" >"$TEST_TMPDIR/repo-paths.txt"
assert_eq "--repo resolves a relative --paths-file from the caller's directory" \
  "$(cd "$TEST_TMPDIR" && bash "$LIST_CORPUS" --repo "$REPO" --paths-file repo-paths.txt 2>/dev/null | jq -r '.files[0]')" \
  "docs/guide.md"
bash "$LIST_CORPUS" --repo "$TEST_TMPDIR/no-such-repo" >/dev/null 2>&1
assert_exit "a nonexistent --repo exits 2" "$?" "2"
bash "$LIST_CORPUS" --repo >/dev/null 2>&1
assert_exit "--repo without a value exits 2" "$?" "2"

UNATTENDED_OUT="$(run_default --unattended 2>/dev/null)"
assert_exit "--unattended exits 0" "$?" "0"
assert_eq "--unattended produces the same corpus as an interactive run" \
  "$UNATTENDED_OUT" "$(run_default 2>/dev/null)"
assert_contains "--help documents --repo" "$(bash "$LIST_CORPUS" --help 2>&1)" "--repo"
assert_contains "--help documents --unattended" "$(bash "$LIST_CORPUS" --help 2>&1)" "--unattended"

RUN_A="$(run_default 2>/dev/null)"
RUN_B="$(run_default 2>/dev/null)"
assert_eq "repeat runs produce identical output" "$RUN_A" "$RUN_B"

printf '%s\n' $'docs/no\x01such.md' >"$TEST_TMPDIR/control-paths.txt"
assert_eq "a path holding a control character is escaped" \
  "$(bash "$LIST_CORPUS" --repo "$REPO" --paths-file "$TEST_TMPDIR/control-paths.txt" 2>/dev/null | jq -c '.declined[0].path_pattern')" \
  '"docs/no\u0001such.md"'

printf '\nPassed: %s  Failed: %s\n' "$((CASE_NUM - FAILED))" "$FAILED"
[[ "$FAILED" -eq 0 ]]
