#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/memory-index-refs-check.sh"

# shellcheck source=plugins/harness-memory/scripts/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/scripts/test-helpers.sh"

REPO="$TEST_TMPDIR/repo"
make_repo "$REPO"
run() { (cd "$REPO" && env -u CLAUDE_CONFIG_DIR HOME="$1" bash "$SCRIPT" "${2:-}"); }

assert_help "$SCRIPT"

H2="$TEST_TMPDIR/h2"
M2=$(mem_dir_for "$H2" "$REPO")
printf '# Index\n- [a.md](a.md)\n- [b.md](b.md)\n' >"$M2/MEMORY.md"
printf 'a\n' >"$M2/a.md"
printf 'b\n' >"$M2/b.md"
OUT=$(run "$H2")
assert_contains "clean index reports OK" "$OUT" "integrity OK"
assert_eq "clean count == 0" "0" "$(run "$H2" --count)"

H3="$TEST_TMPDIR/h3"
M3=$(mem_dir_for "$H3" "$REPO")
printf '# Index\n- [a.md](a.md)\n- [gone.md](gone.md)\n' >"$M3/MEMORY.md"
printf 'a\n' >"$M3/a.md"
OUT=$(run "$H3")
assert_contains "flags M2-missing" "$OUT" "M2-missing"
assert_contains "names the missing file" "$OUT" "gone.md"

H4="$TEST_TMPDIR/h4"
M4=$(mem_dir_for "$H4" "$REPO")
printf '# Index\n- [a.md](a.md)\n' >"$M4/MEMORY.md"
printf 'a\n' >"$M4/a.md"
printf 'orphan\n' >"$M4/loose.md"
OUT=$(run "$H4")
assert_contains "flags M2-orphan" "$OUT" "M2-orphan"
assert_contains "names the orphan file" "$OUT" "loose.md"
assert_eq "orphan count == 1" "1" "$(run "$H4" --count)"

H8="$TEST_TMPDIR/h8"
M8=$(mem_dir_for "$H8" "$REPO")
printf '# Index\n- [docs](https://example.com/page.md)\n- [a](./a.md)\n' >"$M8/MEMORY.md"
printf 'a\n' >"$M8/a.md"
assert_eq "a web link is not a topic file and ./ names one in the memory dir" "0" "$(run "$H8" --count)"

H5="$TEST_TMPDIR/h5"
M5DIR=$(mem_dir_for "$H5" "$REPO")
printf '# Index\n- [a.md](a.md)\n' >"$M5DIR/MEMORY.md"
printf 'a\n' >"$M5DIR/a.md"
printf 'staging\n<!-- memory-index-orphan-ignore -->\n' >"$M5DIR/staging.md"
OUT=$(run "$H5")
assert_not_contains "opt-out orphan not flagged" "$OUT" "staging.md"
assert_eq "opt-out count == 0" "0" "$(run "$H5" --count)"

H6="$TEST_TMPDIR/h6"
mem_dir_for "$H6" "$REPO" >/dev/null
rc=0
OUT=$(run "$H6") || rc=$?
assert_exit "fresh exits 0" 0 "$rc"
assert_contains "fresh reports no MEMORY.md" "$OUT" "No MEMORY.md"

H7="$TEST_TMPDIR/h7"
NONREPO="$TEST_TMPDIR/plain7"
mkdir -p "$NONREPO"
NSLUG=$(path_slug "$(cd "$NONREPO" && pwd)")
M7="$H7/.claude/projects/$NSLUG/memory"
mkdir -p "$M7"
printf '# Index\n- [gone.md](gone.md)\n' >"$M7/MEMORY.md"
rc=0
OUT=$(cd "$NONREPO" && env -u GIT_DIR -u CLAUDE_CONFIG_DIR HOME="$H7" bash "$SCRIPT") || rc=$?
assert_exit "non-repo exits 0" 0 "$rc"
assert_contains "non-repo cwd store is checked" "$OUT" "M2-missing"

report_and_exit
