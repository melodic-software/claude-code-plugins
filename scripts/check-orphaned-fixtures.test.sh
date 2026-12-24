#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SELF_DIR/check-orphaned-fixtures.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

repo=""

mk_repo() {
  local out="$1"
  fixture_tree::build "$out" --sut "$SCRIPT" || return 1
  printf '%s' "${2:-}" >"${!out}/scripts/orphaned-fixtures-baseline.txt"
}

seed_skill() {
  local repo="$1" skill="$2" files_entry="$3"
  mkdir -p "$repo/$skill/evals/fixtures"
  cat >"$repo/$skill/evals/evals.json" <<JSON
{ "skill_name": "s", "evals": [ { "id": 1, "prompt": "p", "files": [$files_entry] } ] }
JSON
}

run_check() {
  (cd "$1" && bash scripts/check-orphaned-fixtures.sh --check 2>&1)
}

expect_clean() {
  local out
  if out="$(run_check "$repo")"; then ok "$1"; else fail "$1: $out"; fi
}

expect_orphan() {
  local label="$1" orphan="$2" consumed="${3:-}" out rc
  out="$(run_check "$repo")"
  rc=$?
  if [[ $rc -ne 0 && "$out" == *"ORPHANED FIXTURE"*"$orphan"* ]] &&
    [[ -z "$consumed" || "$out" != *"$consumed is"* ]]; then
    ok "$label"
  else
    fail "$label: rc=$rc out='$out'"
  fi
}

mk_repo repo
seed_skill "$repo" "plugins/p/skills/s" '"evals/fixtures/used.md"'
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/used.md"
expect_clean "files[]-referenced fixture passes --check"
rm -rf "$repo"

mk_repo repo
seed_skill "$repo" "plugins/p/skills/s" '"evals/fixtures/a.md", "evals/fixtures/b.md"'
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/a.md"
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/b.md"
expect_clean "two files[]-referenced fixtures in one grader both pass --check"
rm -rf "$repo"

mk_repo repo
seed_skill "$repo" "plugins/p/skills/s" ''
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/by-test.md"
mkdir -p "$repo/plugins/p/skills/s/scripts"
printf 'assert_on fixtures/by-test.md\n' >"$repo/plugins/p/skills/s/scripts/thing.test.sh"
expect_clean "test-asserted fixture passes --check"
rm -rf "$repo"

mk_repo repo
seed_skill "$repo" "plugins/p/skills/s" ''
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/x\\b.json" # portability-ok: literal backslash in the fixture basename, not a GNU grep word boundary
mkdir -p "$repo/plugins/p/skills/s/scripts"
printf 'assert_on fixtures/x\\b.json\n' >"$repo/plugins/p/skills/s/scripts/thing.test.sh" # portability-ok: names the same literal-backslash basename
expect_clean "fixture basename with a single backslash is consumed when a same-skill test names it"
rm -rf "$repo"

mk_repo repo
seed_skill "$repo" "plugins/p/skills/s" '"evals/fixtures/valid.json"'
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/valid.json"
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/valid.json.bak"
expect_orphan "suffix sibling of a referenced fixture red-lines (bounded basename match)" "valid.json.bak" "fixtures/valid.json"
rm -rf "$repo"

mk_repo repo
seed_skill "$repo" "plugins/p/skills/s" '"evals/fixtures/valid.json.bak"'
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/valid.json.bak"
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/valid.json"
expect_orphan "files[] path match is exact (substring of a longer referenced path does not consume)" "fixtures/valid.json is" "valid.json.bak"
rm -rf "$repo"

mk_repo repo
seed_skill "$repo" "plugins/p/skills/a" ''
seed_skill "$repo" "plugins/p/skills/b" ''
printf 'x\n' >"$repo/plugins/p/skills/a/evals/fixtures/shared.md"
printf 'x\n' >"$repo/plugins/p/skills/b/evals/fixtures/shared.md"
mkdir -p "$repo/plugins/p/skills/a/scripts"
printf 'assert_on fixtures/shared.md\n' >"$repo/plugins/p/skills/a/scripts/thing.test.sh"
expect_orphan "sibling skill's same-named fixture is not conflated (test basename scoped to owning skill)" "skills/b/evals/fixtures/shared.md" "skills/a/evals/fixtures/shared.md"
rm -rf "$repo"

mk_repo repo
seed_skill "$repo" "plugins/p/skills/b" ''
printf 'x\n' >"$repo/plugins/p/skills/b/evals/fixtures/by-plugin-test.md"
mkdir -p "$repo/plugins/p/tools"
printf 'assert_on skills/b/evals/fixtures/by-plugin-test.md\n' >"$repo/plugins/p/tools/suite.test.sh"
expect_clean "plugin-root test consuming by plugin-relative path passes --check"
rm -rf "$repo"

mk_repo repo
mkdir -p "$repo/plugins/p/skills/s/evals/fixtures"
cat >"$repo/plugins/p/skills/s/evals/evals.json" <<'JSON'
{ "evals": [ { "id": 1, "prompt": "open evals/fixtures/prose-only.md and grade the summary", "files": [] } ] }
JSON
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/prose-only.md"
expect_orphan "fixture named only in an eval prompt (empty files[]) is an orphan (consumption scoped to files[])" "prose-only.md"
rm -rf "$repo"

mk_repo repo
mkdir -p "$repo/plugins/p/evals/case-a" "$repo/plugins/p/evals/fixtures"
printf 'bash ../fixtures/seed.sh direct.sh=src/direct.sh\n' >"$repo/plugins/p/evals/case-a/scaffold.sh"
printf 'cp fixtures/via-seed.md.txt docs/via-seed.md\n' >"$repo/plugins/p/evals/fixtures/seed.sh"
printf 'x\n' >"$repo/plugins/p/evals/fixtures/direct.sh.txt"
printf 'x\n' >"$repo/plugins/p/evals/fixtures/via-seed.md.txt"
expect_clean "fixtures seeded by a case scaffold or seed script pass --check"
printf 'x\n' >"$repo/plugins/p/evals/fixtures/unnamed.md.txt"
expect_orphan "a fixture no scaffold or seed names is still an orphan" "unnamed.md.txt"
rm -f "$repo/plugins/p/evals/fixtures/unnamed.md.txt"
printf 'cp fixtures/stray.md.txt docs/stray.md\n' >"$repo/plugins/p/evals/fixtures/unused-seed.sh"
printf 'x\n' >"$repo/plugins/p/evals/fixtures/stray.md.txt"
expect_orphan "a fixture named only by a seed no scaffold runs is an orphan" "stray.md.txt"
rm -rf "$repo"

mk_repo repo
mkdir -p "$repo/plugins/p/evals/case-c" "$repo/plugins/p/evals/fixtures/pages/sub"
printf 'bash ../fixtures/stage-pages.sh\n' >"$repo/plugins/p/evals/case-c/scaffold.sh"
cat >"$repo/plugins/p/evals/fixtures/stage-pages.sh" <<'SH'
cp -R "$(dirname "$0")/pages" pages
SH
printf 'x\n' >"$repo/plugins/p/evals/fixtures/pages/one.md"
printf 'x\n' >"$repo/plugins/p/evals/fixtures/pages/sub/two.md"
expect_clean "every file under a fixture directory a helper copies from its own directory passes --check"
cat >"$repo/plugins/p/evals/fixtures/stage-pages.sh" <<'SH'
cp -R "$(dirname "${BASH_SOURCE[0]}")"/pages pages
SH
expect_clean "the BASH_SOURCE own-directory form also consumes the directory"
printf 'bash ../fixtures/stage-pages.sh\ncp -R ../fixtures/pages pages\n' >"$repo/plugins/p/evals/case-c/scaffold.sh"
printf ': no copy\n' >"$repo/plugins/p/evals/fixtures/stage-pages.sh"
expect_clean "every file under a fixture directory a scaffold copies wholesale passes --check"
printf 'bash ../fixtures/stage-pages.sh\n' >"$repo/plugins/p/evals/case-c/scaffold.sh"
cat >"$repo/plugins/p/evals/fixtures/stage-pages.sh" <<'SH'
cp "$(dirname "$0")/pages/one.md" one.md
SH
expect_orphan "a seeder naming one file under a directory consumes only that file" "pages/sub/two.md" "pages/one.md"
cat >"$repo/plugins/p/evals/fixtures/stage-pages.sh" <<'SH'
mkdir -p pages
cp ../fixtures/pages/one.md pages/one.md
SH
expect_orphan "an output directory sharing the fixture directory's name consumes nothing" "pages/sub/two.md" "pages/one.md"
rm -rf "$repo"

mk_repo repo
mkdir -p "$repo/plugins/p/evals/case-b" "$repo/plugins/p/skills/s/evals/fixtures/cfg"
printf 'au_copy cfg/test_plugin_case.py test_plugin_case.py\n' >"$repo/plugins/p/evals/case-b/scaffold.sh"
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/cfg/test_plugin_case.py"
expect_clean "a skill fixture a plugin-level case scaffold copies passes --check"
printf 'au_copy other/test_plugin_case.py test_plugin_case.py\n' >"$repo/plugins/p/evals/case-b/scaffold.sh"
expect_orphan "a plugin-level scaffold naming only the basename under another path does not consume a skill fixture" "test_plugin_case.py"
printf 'au_copy xcfg/test_plugin_case.py test_plugin_case.py\n' >"$repo/plugins/p/evals/case-b/scaffold.sh"
expect_orphan "a plugin-level scaffold naming the path only inside a longer path does not consume a skill fixture" "test_plugin_case.py"
rm -f "$repo/plugins/p/skills/s/evals/fixtures/cfg/test_plugin_case.py"
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/valid.json"
printf 'au_copy invalid.json x\nau_copy valid.json y\n' >"$repo/plugins/p/evals/case-b/scaffold.sh"
expect_orphan "a flat skill fixture is not consumed by a plugin-level scaffold" "valid.json"
rm -f "$repo/plugins/p/skills/s/evals/fixtures/valid.json"
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/cfg/test_plugin_case.py"
rm -f "$repo/plugins/p/evals/case-b/scaffold.sh"
expect_orphan "control: the same skill fixture with no scaffold naming it is an orphan" "test_plugin_case.py"
rm -rf "$repo"

mk_repo repo
seed_skill "$repo" "plugins/p/skills/s" ''
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/orphan.md"
expect_orphan "un-consumed fixture fails --check (synthetic orphan caught)" "orphan.md"
rm -rf "$repo"

mk_repo repo $'plugins/p/skills/s/evals/fixtures/orphan.md\n'
seed_skill "$repo" "plugins/p/skills/s" ''
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/orphan.md"
expect_clean "grandfathered orphan (exact path) passes --check"
rm -rf "$repo"

mk_repo repo $'plugins/p/skills/s/evals/fixtures/valid.json\n'
seed_skill "$repo" "plugins/p/skills/s" ''
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/valid.json"
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/valid.json.bak"
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/valid.jsonl"
out="$(run_check "$repo")"
rc=$?
if [[ $rc -ne 0 && "$out" == *"valid.json.bak"* && "$out" == *"valid.jsonl"* ]]; then ok "prefix-sibling of a baselined path red-lines (exact-match, no grandfather leak)"; else fail "baseline prefix-leak not caught: rc=$rc out='$out'"; fi
rm -rf "$repo"

mk_repo repo $'plugins/p/skills/s/evals/fixtures/gone.md\n'
seed_skill "$repo" "plugins/p/skills/s" '"evals/fixtures/used.md"'
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/used.md"
out="$(run_check "$repo")"
rc=$?
if [[ $rc -ne 0 && "$out" == *"STALE BASELINE"* ]]; then ok "stale baseline entry fails --check"; else fail "stale baseline not caught: rc=$rc out='$out'"; fi
rm -rf "$repo"

mk_repo repo
seed_skill "$repo" "plugins/p/skills/s" '"evals/fixtures/used.md"'
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/used.md"
printf 'x\n' >"$repo/plugins/p/skills/s/evals/fixtures/orphan.md"
out="$(cd "$repo" && bash scripts/check-orphaned-fixtures.sh discover 2>/dev/null)"
if [[ "$out" == *"CONSUMED"*"used.md"* && "$out" == *"ORPHAN"*"orphan.md"* ]]; then ok "discover labels CONSUMED and ORPHAN"; else fail "discover mislabels: '$out'"; fi
rm -rf "$repo"

mk_repo repo
(cd "$repo" && bash scripts/check-orphaned-fixtures.sh --nonsense >/dev/null 2>&1)
if [[ $? -eq 2 ]]; then ok "bad mode -> exit 2"; else fail "bad mode did not exit 2"; fi
rm -rf "$repo"

test_harness::report
