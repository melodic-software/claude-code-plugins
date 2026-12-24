#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"
WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 STANDARDS_DIR="$WORK/standards"
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG GIT_INDEX_FILE

expect() {
  if [[ "$2" == "$3" ]]; then ok "$1"; else bad "$1" "want [$2] got [$3]"; fi
}
run() {
  OUT="$(bash "$ROOT/scripts/standards-file.sh" "$@" 2>"$WORK/err")"
  RC=$?
}
said() { grep -c "$1" "$WORK/err"; }

git init -q -b main "$STANDARDS_DIR"
printf 'merged\n' >"$STANDARDS_DIR/tool.toml"
git -C "$STANDARDS_DIR" add -A
git -C "$STANDARDS_DIR" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m merged
git -C "$STANDARDS_DIR" update-ref refs/remotes/origin/main HEAD
printf 'edited\n' >"$STANDARDS_DIR/tool.toml"
printf 'new\n' >"$STANDARDS_DIR/unmerged.toml"

run tool.toml
expect "the printed file has the merged text, not the checked-out one" "0|merged" "$RC|$(cat "$OUT")"
run unmerged.toml
expect "a file that is only checked out: exit 1 and nothing on standard output" "1|" "$RC|$OUT"
expect "and the line gives the fix" 1 "$(said 'unmerged.toml at origin/main .* Fix: merge it in the standards repository')"
run absent.toml
expect "a file that the clone lacks: exit 1 and nothing on standard output" "1|" "$RC|$OUT"
expect "and the line gives the fix" 1 "$(said "^standards-file: STANDARDS_DIR $STANDARDS_DIR has no absent.toml. Fix: set it to a current clone of melodic-software/standards\. ")"
GHQ_ROOT="$WORK/ghq" HOME="$WORK" STANDARDS_DIR="" run tool.toml
expect "without STANDARDS_DIR and without a clone the line names the ghq root's clone" "1||1" \
  "$RC|$OUT|$(said 'no clone of melodic-software/standards has tool.toml. Fix: ghq get --update melodic-software/standards\. ')"
run
expect "no path is a usage error" "2|" "$RC|$OUT"

test_harness::report standards-file
