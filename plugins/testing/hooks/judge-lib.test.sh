#!/usr/bin/env bash
# shellcheck disable=SC2016 # judge-lib code in single quotes runs in the child shell
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=../lib/test-ok-fail.sh
source "$HOOK_DIR/../lib/test-ok-fail.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

judge_lib() { bash -c 'source "$1/scanner-run.sh" && source "$1/judge-lib.sh" && eval "$2"' _ "$HOOK_DIR" "$1"; }

rule="$(judge_lib 'judge::read_rule r "/tmp/a*b[c]?"; printf %s "$r"')"
assert_contains "read rule escapes glob characters in the directory" "$rule" 'Read(//tmp/a\*b\[c\]\?/**)'

FD="$TMP/findings-dir"
mkdir -p "$FD/repo" "$FD/outside" "$FD/data"
ln -s "$FD/outside" "$FD/repo/.work"
fdir_cd() { (cd "$FD/repo" && DATA="$FD/data" judge_lib 'judge::findings_dir "$PWD" main; printf %s "$FDIR"' 2>/dev/null); }
fdir="$(fdir_cd)"
assert_contains "a symlinked .work sends findings to the data dir" "$fdir" "$FD/data/findings"
assert_empty "nothing is written through a symlinked .work" "$(ls -A "$FD/outside")"
rm "$FD/repo/.work"
mkdir -p "$FD/repo/.work"
printf 'keep\n' >"$FD/outside/target"
ln -s "$FD/outside/target" "$FD/repo/.work/.gitignore"
fdir="$(fdir_cd)"
assert_contains "a symlinked .work/.gitignore sends findings to the data dir" "$fdir" "$FD/data/findings"
assert_contains "the symlinked .gitignore's target is untouched" "$(cat "$FD/outside/target")" "keep"

echo
echo "$PASS passed, $FAIL failed"
((FAIL == 0))
