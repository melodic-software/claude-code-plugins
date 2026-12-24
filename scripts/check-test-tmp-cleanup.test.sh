#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT_SRC="$SCRIPT_DIR/check-test-tmp-cleanup.sh"

# shellcheck source=lib/test-harness.sh
. "$SCRIPT_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SCRIPT_DIR/lib/fixture-tree.sh"

MK="mk"'temp'

write_clean() { printf 'd=$(%s -d)\ntrap '"'"'rm -rf "$d"'"'"' EXIT\n' "$MK" >"$1"; }
write_offender() { printf 'd=$(%s -d)\nrm -rf "$d"\n' "$MK" >"$1"; }
write_fixture_user() { printf 'fixture_tree::build f\nln -s /usr/bin/%s f/bin/\n' "$MK" >"$1"; }
write_comment_only() { printf '# uses %s somewhere else\necho hi\n' "$MK" >"$1"; }

write_js_offender() { printf 'const d = mkdtempSync(join(tmpdir(), "x-"));\n' >"$1"; }
write_js_unbound() { printf 'after(() => {});\nconst f = join(mkdtempSync(join(tmpdir(), "x-")), "f");\n' >"$1"; }
write_js_hooked() { printf 'after(() => rmSync(d));\nconst d = mkdtempSync(join(tmpdir(), "x-"));\n' >"$1"; }
write_js_helper() { printf 'import { tempDir } from "../lib/test-tmp.mjs";\nconst d = tempDir("x-");\n' >"$1"; }
write_js_bare_beside_helper() { printf 'import { tempDir } from "../lib/test-tmp.mjs";\nconst d = mkdtempSync(join(tmpdir(), "x-"));\n' >"$1"; }
write_js_under_root() { printf 'after(() => {});\nconst d = join(mkdtempSync(join(root, "x-")), "f");\n' >"$1"; }

mk_repo() {
  local dir
  fixture_tree::build "$1" --sut "$SUT_SRC" --git || return 1
  dir="${!1}"
  mkdir -p "$dir/plugins/p"
  write_clean "$dir/plugins/p/clean.test.sh"
  write_comment_only "$dir/plugins/p/comment.test.sh"
}

commit_case() {
  git_test_config "$1" add -A >/dev/null
  git_test_config "$1" commit -qm case >/dev/null
}

run_case() {
  local label="$1" expected="$2" setup="$3"
  shift 3
  test_harness::check_case mk_repo check-test-tmp-cleanup.sh "$label" "$expected" \
    "$setup && commit_case \"\$PWD\"" "$@"
}

run_case "clean suites pass" 0 ":"

run_case "an offender fails and is named" 1 \
  "$(declare -f write_offender); MK=$MK; write_offender plugins/p/bad.test.sh" \
  "plugins/p/bad.test.sh"

run_case "a suite cleaned by fixture_tree::build passes" 0 \
  "$(declare -f write_fixture_user); MK=$MK; write_fixture_user plugins/p/ft.test.sh"

run_case "a JS suite with a tmpdir folder and no removal hook fails and is named" 1 \
  "$(declare -f write_js_offender); write_js_offender plugins/p/bad.test.mjs" \
  "plugins/p/bad.test.mjs"

run_case "a TypeScript suite with a tmpdir folder and no removal hook fails and is named" 1 \
  "$(declare -f write_js_offender); write_js_offender plugins/p/bad.test.ts" \
  "plugins/p/bad.test.ts"

run_case "a JS suite whose folder is never bound to a name fails despite a hook" 1 \
  "$(declare -f write_js_unbound); write_js_unbound plugins/p/unbound.test.mjs" \
  "plugins/p/unbound.test.mjs"

run_case "a JS suite that imports the helper and still makes a bare tmpdir folder fails and is named" 1 \
  "$(declare -f write_js_bare_beside_helper); write_js_bare_beside_helper plugins/p/bare.test.mjs" \
  "plugins/p/bare.test.mjs"

run_case "JS suites with a removal hook, the helper, or a folder under a cleaned root pass" 0 \
  "$(declare -f write_js_hooked write_js_helper write_js_under_root); write_js_hooked plugins/p/h.test.mjs; write_js_helper plugins/p/t.test.js; write_js_under_root plugins/p/r.test.mjs"

repo=""
if mk_repo repo; then
  write_offender "$repo/plugins/p/bad.test.sh"
  commit_case "$repo"
  test_harness::assert_discover_quiet "$repo/scripts/check-test-tmp-cleanup.sh"
else
  fail "discover mode: fixture build failed"
fi

test_harness::assert_unknown_mode "$SUT_SRC"

test_harness::report
