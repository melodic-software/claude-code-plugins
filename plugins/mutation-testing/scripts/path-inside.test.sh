#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUT="$SCRIPT_DIR/path-inside.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

fails=0
pass() { printf 'ok   - %s\n' "$1"; }
fail() {
  printf 'FAIL - %s\n' "$1" >&2
  fails=$((fails + 1))
}

last_out=""
run() {
  local expected="$1" label="$2"
  shift 2
  local actual
  last_out="$(bash "$SUT" "$@" 2>&1)"
  actual=$?
  if [[ "$actual" -eq "$expected" ]]; then
    pass "$label (exit $actual)"
  else
    fail "$label - expected exit $expected, got $actual: $last_out"
  fi
}

has() {
  if [[ "$last_out" == *"$1"* ]]; then
    pass "$2"
  else
    fail "$2 - output was: $last_out"
  fi
}

root="$WORK/checkout"
outside="$WORK/outside"
mkdir -p "$root/src/inner" "$outside"
printf 'x\n' >"$root/src/calc.py"
printf 'x\n' >"$root/src/inner/deep.py"
printf 'secret\n' >"$outside/secret.py"
ln -s "$outside" "$root/src/escape"
ln -s "$outside/secret.py" "$root/src/leak.py"
ln -s "$root/src/calc.py" "$root/src/alias.py"
ln -s "$root/src/inner" "$root/src/inner-link"
ln -s "$root" "$root/src/rootlink"
ln -s "$outside/no-such-dir" "$root/src/gone"
ln -s "$root/src/no-such-dir" "$root/src/gone-in"
ln -s ../../outside/no-such-dir "$root/src/gone-rel"
ln -s loop-b "$root/src/loop-a"
ln -s loop-a "$root/src/loop-b"
ln -s escape/../no-such-dir "$root/src/gone-dotdot"
ln -s no-such/../../.. "$root/src/dotdot-up"
ln -s no-such-dir "$root/src/gone-in-rel"
for i in $(seq 0 39); do ln -s "chain41-$((i + 1))" "$root/src/chain41-$i"; done
ln -s no-such-dir "$root/src/chain41-40"
for i in $(seq 0 38); do ln -s "chain40-$((i + 1))" "$root/src/chain40-$i"; done
ln -s no-such-dir "$root/src/chain40-39"

paths="$WORK/paths.txt"
cat >"$paths" <<'PATHS'
src/calc.py
src/inner/deep.py
src/alias.py
src/inner-link/deep.py
PATHS
run 0 "paths that resolve inside the checkout pass" -- "$root" "$paths"
has "inside 1 src/calc.py" "a plain file is inside"
has "inside 3 src/alias.py" "a symlink to a file inside is inside"
has "inside 4 src/inner-link/deep.py" "a path through a symlinked directory inside is inside"

hostile="$WORK/hostile.txt"
cat >"$hostile" <<'PATHS'
../outside/secret.py
/etc/hostname
src/escape/secret.py
src/leak.py
src\..\..\outside\hidden.py
~/secret.py

src/missing.py
src/$(touch ran).py
.
./.
src
src/escape/no-such-file
src/rootlink
src/gone/x
src/gone-in/x
src/gone-rel/x
src/loop-a/x
src/gone-dotdot/x
src/dotdot-up/x
src/gone-in-rel/x
src/chain41-0/x
src/chain40-0/x
PATHS
run 1 "any path that does not resolve inside the checkout fails" -- "$root" "$hostile"
has "outside 1 ../outside/secret.py" "a .. segment is outside"
has "outside 2 /etc/hostname" "an absolute path is outside"
has "outside 3 src/escape/secret.py" "a symlinked directory pointing out is outside"
has "outside 4 src/leak.py" "a symlinked file pointing out is outside"
has 'outside 5 src\..\..\outside\hidden.py' "a backslash path is outside"
has "outside 6 ~/secret.py" "a home-relative path is outside"
has "outside 7 " "an empty line is outside"
has "missing 8 src/missing.py" "a path naming no file is reported missing"
# shellcheck disable=SC2016 # the literal, unexpanded text is the expected output
has 'missing 9 src/$(touch ran).py' "a path is read as data, not expanded"
has "missing 10 ." "the checkout root itself names no file"
has "missing 11 ./." "a path of only . segments names no file"
has "missing 12 src" "a directory names no file"
has "outside 13 src/escape/no-such-file" "a missing leaf under a symlink pointing out is outside, not missing"
has "missing 14 src/rootlink" "a symlink to the checkout root names no file"
has "outside 15 src/gone/x" "a missing path under a dangling symlink pointing out is outside"
has "missing 16 src/gone-in/x" "a missing path under a dangling symlink pointing inside is missing"
has "outside 17 src/gone-rel/x" "a missing path under a relative dangling symlink pointing out is outside"
has "outside 18 src/loop-a/x" "a missing path under a symlink loop is outside"
has "outside 19 src/gone-dotdot/x" "a dangling symlink whose .. follows a link pointing out is outside"
has "outside 20 src/dotdot-up/x" "a dangling symlink whose .. follows a missing directory is outside"
has "missing 21 src/gone-in-rel/x" "a relative dangling symlink resolves against its own directory"
has "outside 22 src/chain41-0/x" "a dangling symlink chain of 41 hops is outside"
has "missing 23 src/chain40-0/x" "a dangling symlink chain of exactly 40 hops pointing inside is missing"
if [[ -e "$root/ran" || -e "$WORK/ran" || -e "ran" ]]; then
  fail "a path's text ran as a command"
else
  pass "a path's text runs nothing"
fi

printf 'x\n' >"$root/evil"
ln -s "$outside/secret.py" "$root/evil"$'\r'
crfile="$WORK/cr.txt"
printf 'evil\r\nsrc/calc.py\n' >"$crfile"
run 1 "a carriage return in a path is refused, not stripped" -- "$root" "$crfile"
has "outside 1 evil" "the CR line is outside even though evil without it is a regular file"
has "inside 2 src/calc.py" "the next line is still graded"
has "lines 2" "the line count is printed"

nl=$'\n'
mkdir "$root/d$nl" "$root/d"
ln -s "$outside/secret.py" "$root/d$nl/x"
printf 'x\n' >"$root/d/x"
ln -s "d$nl" "$root/link"
nlfile="$WORK/nl.txt"
printf 'link/x\n' >"$nlfile"
run 1 "a symlinked directory whose target ends in a newline is not checked as its sibling" -- "$root" "$nlfile"
has "outside 1 link/x" "the newline-named target is outside, not the regular d/x"

tabfile="$WORK/tab.txt"
printf 'src/calc.py\tx\n' >"$tabfile"
run 1 "any other control character is refused" -- "$root" "$tabfile"
has "outside 1 " "the tab line is outside"

run 0 "a clean file reports its line count" -- "$root" "$paths"
has "lines 4" "four paths, four lines"

run 2 "no arguments is a usage error"
run 2 "a missing paths file is a usage error" -- "$root" "$WORK/no-such-file"
run 2 "a missing root is a usage error" -- "$WORK/no-such-root" "$paths"
run 0 "--help exits clean" --help
has "path-inside.sh [--] <checkout-root> <paths-file>" "--help prints the usage"

echo
if [[ $fails -eq 0 ]]; then
  echo "all path-inside.sh contract tests passed"
  exit 0
fi
echo "$fails path-inside.sh contract test(s) failed" >&2
exit 1
