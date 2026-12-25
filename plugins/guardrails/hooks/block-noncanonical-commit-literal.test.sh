#!/usr/bin/env bash
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
# shellcheck disable=SC2034 # false-positive: read by expect_command
GUARD_UNDER_TEST="$HOOK_DIR/block-noncanonical-commit.sh"

NL=$'\n'
while IFS= read -r cmd; do expect_command "allowed: $cmd" "$cmd" 0; done <<'CASES'
T='Co-Authored-By: A <a@example.invalid>'; git commit -qm "docs: a page$T"
n=3; git commit -qm "test: $n lines"
n=3; git commit -qm"test: ${n} lines"
n=3; git commit --message="test: $n lines"
export T=x; git commit -m "docs: a $T"
T=$'\n\nx'; git commit -m "docs: a$T" 2>&1 | tail -1
a=x; T="$a y"; git commit -m "docs: a $T"
T=x; T+=y; git commit -m "docs: a $T"
T=x; git commit -m "docs: a $T costs \$5"
for n in 1 2; do git commit -qm "test: $n"; done
for n in 1 2; do (cd "$n"; git commit -qm "test: $n"); done
for r in a b; do case $r in a) s=one ;; *) s=two ;; esac; git add -A && git commit -qm "docs: $s"; done
c() { git commit -qm "$1"; }; c 'docs: a'
c() { git commit -qm "docs: $2"; }; c 'x' "a page"
step(){ msg=$2; git commit -qam "$msg $T"; }; T=x; step a 'docs: b'
cd . && T=x && git commit -m "docs: a $T"
T=x && git add -A && git commit -m "docs: a $T"
T=x; if true; then git commit -m "docs: a $T"; fi
if true; then T=x; git commit -m "docs: a $T"; fi
if true && T=x; then git commit -m "docs: a $T"; fi
if true; then T=x; elif false; then T=y; else T=z; fi; git commit -m "docs: a $T"
T=x; if true; then T=y; fi; git commit -m "docs: a $T"
T=x; true && T=y; git commit -m "docs: a $T"
while true; do T=x; git commit -m "docs: a $T"; done
f(){ git commit -m "docs: a $T"; }; T=x; if true; then f; fi
for n in a b; do :; done; git commit -m "docs: a $n"
x='a b'; for n in $x; do git commit -m "docs: a $n"; done
{ T=x; } 2>/dev/null; git commit -m "docs: a $T"
{ T=x; git commit -m "docs: a $T"; } >log
{ T=x; } >log && git commit -m "docs: a $T"
T=x >log; git commit -m "docs: a $T"
{ T=x; } >/dev/null 2>&1; git commit -m "docs: a $T"
for n in {a,b}; do :; done; git commit -m "docs: a $n"
f(){ local -r T=x; git commit -m "docs: a $T"; }; f
declare -gx T=x; git commit -m "docs: a $T"
CASES
expect_command "allowed: a trailer on lines of its own" "T='${NL}Co-Authored-By: A <a@example.invalid>'${NL}git commit -q -m \"docs: a${NL}${NL}Body.${NL}\$T\"" 0

while IFS= read -r cmd; do expect_command "refused: $cmd" "$cmd" 2; done <<'CASES'
git commit -m "docs: costs $FOO"
n=3; git commit -qm "test: $n of $m"
git commit -qm "docs: set x=1, then $x"
ax=1; git commit -qm "docs: a $x"
T=x git commit -m "docs: a $T"
git commit -m "docs: a $T"; T=x
(T=x); git commit -m "docs: a $T"
T=x | cat; git commit -m "docs: a $T"
T=x & git commit -m "docs: a $T"
echo T=1; git commit -m "docs: a $T"
T=x; unset T; git commit -m "docs: a $T"
T=x; read -r T; git commit -m "docs: a $T"
T=x; mapfile T <f; git commit -m "docs: a $T"
T=x; printf -v T %s "$y"; git commit -m "docs: a $T"
T=x; eval "$y"; git commit -m "docs: a $T"
T=x; . ./env.sh; git commit -m "docs: a $T"
T=x; source env.sh; git commit -m "docs: a $T"
T=x; T=$(id); git commit -m "docs: a $T"
T=x; ((T++)); git commit -m "docs: a $T"
T=$(id); git commit -m "docs: a $T"
T=$y; git commit -m "docs: a $T"
if false; then T=x; fi; git commit -m "docs: a $T"
if false; then T=x; elif false; then T=y; fi; git commit -m "docs: a $T"
if false; then T=x; else :; fi; git commit -m "docs: a $T"
if false; then T=x; else git commit -m "docs: a $T"; fi
if false; then :; elif T=x; then :; fi; git commit -m "docs: a $T"
false && T=x; git commit -m "docs: a $T"
true || T=x; git commit -m "docs: a $T"
false && T=x || git commit -m "docs: a $T"
! { false && T=x; } && git commit -m "docs: a $T"
while false; do T=x; done; git commit -m "docs: a $T"
for n in $x; do T=x; done; git commit -m "docs: a $T"
for n in; do :; done; git commit -m "docs: a $n"
x=; for n in $x; do :; done; git commit -m "docs: a $n"
c(){ for n in $1; do :; done; git commit -m "docs: a $n"; }; c ''
shopt -s nullglob; for n in *.none; do :; done; git commit -m "docs: a $n"
false && n=x; select n in a b; do :; done; git commit -m "docs: a $n"
{ T=x; } <none; git commit -m "docs: a $T"
export T=x <none; git commit -m "docs: a $T"
for n in a b; do :; done <none; git commit -m "docs: a $n"
! { T=x; } <none; git commit -m "docs: a $T"
if { T=x; } <none; then :; fi; git commit -m "docs: a $T"
{ T=x; } >&7; git commit -m "docs: a $T"
{ T=x; } 2>&/dev/null; git commit -m "docs: a $T"
{ T=x; } {q}>&-; git commit -m "docs: a $T"
for n in {,}; do :; done; git commit -m "docs: a $n"
local T=x; git commit -m "docs: a $T"
export -x T=x; git commit -m "docs: a $T"
readonly -g T=x; git commit -m "docs: a $T"
f(){ git commit -m "docs: a $T"; }; F=f; $F; T=x; f
run(){ "$@"; }; f(){ git commit -m "docs: a $T"; }; run f; T=x; f
c(){ git commit -m "docs: $1"; }; F=c; $F "$x"; c a
S=shift; c(){ $S 1; git commit -m "docs: $1"; }; c a "$x"
case $r in a) T=x ;; esac; git commit -m "docs: a $T"
case $r in a) T=x ;; "*") T=y ;; esac; git commit -m "docs: a $T"
case $r in a) T=x ;; *) ;; esac; git commit -m "docs: a $T"
if false; then T=x; fi; T+=y; git commit -m "docs: a $T"
if false; then T=x; fi; U="$T y"; git commit -m "docs: a $U"
f(){ git commit -m "docs: a $T"; }; if false; then T=x; fi; f
f(){ T=x; }; git commit -m "docs: a $T"
f(){ git commit -m "docs: a $T"; }; f; T=x
T=x; git commit -m "docs: $T uses `ls`"
T=x; git commit -m "docs: $T uses $(ls)"
T=x; git commit -m "docs: $T costs $5"
T=x; git commit -m "docs: ${T:-$(ls)}"
T=x; bash -c 'git commit -m "docs: a $T"'
for n in *; do git commit -m "docs: a $n $(id)"; done
for n in $(ls); do git commit -m "docs: a $n"; done
c() { git commit -qm "docs: $1"; }; c "$(id)"
c() { git commit -qm "docs: $1"; }; c 'a'; c "$x"
c() { shift; git commit -qm "docs: $1"; }; c 'a' "$x"
c() { git commit -qm "docs: $1"; }
CASES

echo
echo "block-noncanonical-commit-literal: $PASS passed, $FAIL failed"
((FAIL == 0))
