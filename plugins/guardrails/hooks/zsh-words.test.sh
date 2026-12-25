#!/usr/bin/env bash

# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/hooks/run-guards.sh plugins/guardrails/hooks/hook-bash-parse.sh plugins/guardrails/hooks/hook-bash-parse.jq plugins/guardrails/hooks/hook-bash-parse-zsh.jq
# test-scope: plugins/guardrails/hooks/hook-bash-bind.jq plugins/guardrails/hooks/hook-git-parse.sh plugins/guardrails/hooks/hook-shell-words.sh
# test-scope: plugins/guardrails/hooks/block-dangerous-git.sh plugins/guardrails/hooks/block-root-delete-target.sh plugins/guardrails/hooks/block-no-verify.sh plugins/guardrails/hooks/block-pr-poller.sh plugins/guardrails/hooks/merge-guard.sh
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
while IFS= read -r name; do unset "$name"; done < <(compgen -e | grep -E '^(CLAUDE_PLUGIN_OPTION_|CLAUDE_CODE_|RUN_GUARDS_|HOOK_)')
export CLAUDE_PLUGIN_ROOT="${HOOK_DIR%/hooks}"
git init -q "$TEST_TMPDIR/repo"

ROW=$(jq -r '.hooks.PreToolUse[] | select(.matcher == "Bash|PowerShell") | .hooks[0].command' "$HOOK_DIR/hooks.json")
RC=0
ERR=""
row() {
  local payload
  payload=$(jq -nc --arg c "$2" --arg d "$TEST_TMPDIR/repo" \
    '{hook_event_name:"PreToolUse",session_id:"s",cwd:$d,tool_name:"Bash",tool_input:{command:$c}}')
  RC=0
  ERR=$(cd "$TEST_TMPDIR/repo" && SHELL=$1 "$BASH" -c "$ROW" <<<"$payload" 2>&1 >/dev/null) || RC=$?
}
expect() {
  local shell=$1 want=$2 cmd
  while IFS= read -r cmd; do
    [[ -n "$cmd" ]] || continue
    cmd=${cmd//<NL>/$'\n'}
    row "/bin/$shell" "$cmd"
    assert_exit "$shell, $want: ${cmd//$'\n'/ <NL> }" "$want" "$RC" "$ERR"
  done
}

expect zsh 0 <<'CASES'
x=(a b c); echo ${x[1,2]}; git log ${x[1,2]}
echo ${(z)$(cat f)}
x='log -1'; zsh -c "git $x"
x='git log'; $=x; grep 'a$=b' f
x=$(cat f); set -- ${=x}; gh api "repos/o/r/commits/$1"
x='a b'; set -- ${=x}; echo $1
x='a b'; ls ${=x} 2>&1 >/dev/null | head
cat > a.txt <<'E'<NL>hi<NL>E<NL>x='a b'; echo ${=x}
python3 - <<'E'<NL>f=lambda x:print((x[0],1) if x else [2]); a=[x for x in 'ab' if (x)]<NL>E<NL>x='a b'; echo ${=x}
f() { echo ${=1}; }; f 'a b'
f='a b'; git log ${=f}
f='a b'; node ${=f}; timeout 5 node ${=f}; env A=1 node ${=f}; python3 ${=f}
ls !(a)
for p in 'one 1' 'two 2'; do set -- ${=p}; echo $1 $2; done
f() { echo $1 $2; }; x='a b'; f ${=x}
f='a.test.ts b.test.ts'; node --test ${=f} 2>&1 | tail -3
P='python3 -I'; ${=P} a.py
sleep 1 &!
sleep 1 &|
sed -n 1,5p =(git show HEAD:a.txt)
source ./env.sh; x='a b'; echo ${=x}
ls *.(jpg|png)(N)
ls -d shape/(a|b)/*.png
magick (video_game)*.png out.png
p='a b'; git log --oneline -- ${=p}
r='refs/pull/1/head refs/pull/2/head'; git fetch -q origin ${=r}
a=(a.ts b.ts); git checkout -q origin/main -- $a
P=$(pgrep -f myserver); kill ${=P}
x='log --oneline'; git ${=x}
g() { git -c user.name=t "$@"; }; g log --oneline; g commit -m x
g() { git push origin "$@"; }; g HEAD:a
echo $((3/2.0))
grep -E "a\\$[0-9.]+" f.txt
bash -c 'grep -E "a\\$[0-9.]+" f.txt'
zsh -f -c 'print -r -- ${(ok)builtins}'
zsh -c 'ls *(N)'
noglob ls a*
repeat 2 echo hi
a=(-n b); grep $a
trap 'rm -f $T' EXIT; ls *(N)
trap 'trap - EXIT; echo x' INT
rm **/*.txt; ls *(N)
git add *(.)
for d in *(/); do git -C ${d:t} status; done
x='a b'; m="Drop --no-verify"; git commit -m $m; echo ${=x}
print 'a b' | head; ls *(N)
setopt extendedglob; ls *(N)
time node ${=x}
echo ${=x} > a.txt 2> b.txt
a='x y'; echo ${=a}; cat > a.txt <<'E'<NL>rm -rf /<NL>E
walk() { for d in "$1"/*; do [ -d "$d" ] && walk "$d"; done; }; walk .
f() { echo "$1"; }; for p in a1 a2 a3 a4 a5 a6 a7 a8 a9 a10 a11 a12 a13 a14 a15 a16 a17; do f $p; done
for a in 1 2 3 4 5 6 7 8 9; do for b in 1 2 3 4 5 6 7 8; do node t.js $a $b; done; done
x='-P 4'; find build -name '*.o' | xargs $x rm -rf
x='status'; f() { if true; then return; fi; x='log --oneline'; }; f; git ${=x}
CASES

expect bash 0 <<'CASES'
trap 'trap - EXIT; echo x' INT
x='log -1'; bash -c "git $x"
echo @(a|b)
ls src/*(a|b)
xargs git log < x
b=$(git branch --show-current); git push origin $b
f=$(mktemp); rm -f $f
x='log --oneline'; git $x
g() { git "$@"; }; g status; g log
f() { git push origin "$@"; }
t=typos; $t --config $(ls a.toml | head -1) x.py
for t in typos; do $t --config $(ls a.toml b.toml | head -1) x.py; done
walk() { for d in "$1"/*; do [ -d "$d" ] && walk "$d"; done; }; walk .
f() { echo "$1"; }; for p in a1 a2 a3 a4 a5 a6 a7 a8 a9 a10 a11 a12 a13 a14 a15 a16 a17; do f $p; done
for a in 1 2 3 4 5 6 7 8 9; do for b in 1 2 3 4 5 6 7 8; do node t.js $a $b; done; done
x='-P 4'; find build -name '*.o' | xargs $x rm -rf
CASES

expect zsh 2 <<'CASES'
x=(push --force); git ${x[1,2]}
git ${(z)$(echo push --force)}
x='push --force'; zsh -c "git $x"
x='git push --force'; $=x
x='pr merge 5'; gh ${=x}
S=/tmp/a; foreach S (/ b); rm -rf $S; end
setopt kshglob; rm -rf /@(etc|x)
rm -rf /(etc|x)
x=$(cat f); set -- ${=x}; git push "$1"
x=$(cat f); git push origin$x${=x}
cat <<'E'<NL>f(x)[*]<NL>E<NL>x='push --force'; git ${=x}
cat > a.txt <<'E'<NL>rm -rf /<NL>E<NL>x='push --force'; git ${=x}
a='x y'; echo ${=a}; cat > a.txt <<'E'<NL>rm -rf /<NL>E<NL>x='push --force'; git ${=x}
x='a b'; set -- ${=x}; git push --force
f() { git push --force ${=1}; }; f 'a b'
x='git push --force'; ${=x}
echo =(git push --force)
x='a b'; echo ${=x}; sleep 1 && git push --force &!
rm -rf /(etc|usr)
rm -rf ~/(a|b)
x=/etc/foo; rm -rf ${x:h}
ls *(e:'git push --force':)
x='a b'; source f; echo ${=x}; git reset --hard
x='push --force'; git ${=x}
x='-rf /'; rm ${=x}
set -- push --force; git $@
set -- push --force; git $*
set -- push --force; git $argv
set -- push --force; git "$@"
a=(push --force); git $a
a=(push --force); git "${a[@]}"
a=(x push); git $a[2] --force
a=(-rf /etc); rm $a
a=(-rf /); rm $a
x='--hard'; git reset ${=x}
for x in '/etc a'; do set -- ${=x}; rm -rf $1; done
for x in 'a b'; do set -- ${=x}; rm -rf /etc/$1; done
set -- $(cat list); rm -rf $1
g() { git "$@"; }; g push --force
g() { git push origin "$@"; }; g --force
x='commit --no-verify -m y'; git ${=x}
x='-m y --no-verify'; git commit ${=x}
x='-c core.hooksPath=/dev/null'; git ${=x} commit
x='/etc -delete'; find ${=x}
x='push --force'; sudo git ${=x}
x='push --force'; timeout 5 git ${=x}
R='rm -rf'; ${=R} /etc
IFS=,; x='push,--force'; git ${=x}
IFS=,; x='-rf,/etc'; rm ${=x}
x=--FORCE; git push ${(L)x}
x=PUSH; git ${(L)x} --force
d=/USR; rm -rf "${(L)d}/bin"
a=(git push --force); eval ${(j: :)a}
x='GIT PUSH --FORCE'; eval ${(L)x}
x='push:--force'; git ${(s.:.)x}
rm -rf /var/tmp/a*(:h)
rm -rf (.git|build)
/usr/bin/(git|nosuch) push --force
ls *(Ne{git push --force})
ls *(oe:'cmd':)
echo ${(Pe)x}
set -- /var/tmp/a; 1=/etc; rm -rf $1
setopt shwordsplit; x='push --force'; git $x; y='a b'; node ${=y}
emulate sh; x='push --force'; git $x
set -A functions g 'git push --force'; g; y='a b'; node ${=y}
alias g='git push --force'; eval g; y='a b'; node ${=y}
noglob git push --force; y='a b'; node ${=y}
noglob git push --force
repeat 3 git push --force
=git push --force
- git push --force
builtin eval 'git push --force'; y='a b'; node ${=y}
emulate sh -c 'git push --force'; y='a b'; node ${=y}
sched +1 git push --force; y='a b'; node ${=y}
trap 'git push --force' EXIT; y='a b'; node ${=y}
trap 'rm -rf /' EXIT; y='a b'; node ${=y}
zmodload zsh/files; zf_rm -rf /etc; y='a b'; node ${=y}
x=/usr/a; rm -rf $x:h
x=/a/b; rm -rf $x:h
x=/a/b; rm -rf "$x:h"
zsh -c 'x="push --force"; git ${=x}'
zsh -c 'git push --force ${=x}'
zsh -o shwordsplit -c 'x="push --force"; git $x'
bash -c 'x="push --force"; git $x'
echo $((3/2.0 + $(git push --force)))
echo $((3/2.0)); git push --force
git push --force<NL>echo 'a
ls )
xargs git push --force < x
rm -rf /*~foo; ls *(N)
rm -rf /^foo; ls *(N)
x=$(cat f); git ${=x}
x=$(cat f); git push ${=x}
x=$(cat f); rm ${=x}
x=$(cat f); ${=x} --force
() { git push --force }
{ rm -rf / }
trap 'git push --force' EXIT
trap 'rm -rf /' EXIT
trap 'rm -rf / "$tmp"' EXIT
zf_rm -rf /
emulate sh -c 'x="push --force"; git $x'
function f { git "$@"; }; f push --force
a=(log); a[1]=push; a[2]=--force; git ${=a}
args=--force; f() { local args=--dry-run; }; f; git push ${=args}
echo x | xargs -0n 1 git push --force
xargs -d'\n' git push --force
xargs -IR git push --force
xargs -IFILES git reset --hard
trap 'eval "git push --force"' EXIT
x=a; echo ${(M)x:#$(git push --force)}
echo ${${x}:#$(git push --force)}
ls /tmp/$(git push --force)/^foo; ls *(N)
echo ${=f}; eval 'foreach i (1) git push --force; end'
echo ${=f}; eval 'ls *(e:"git push --force":)'
eval 'x=$(cat f); git push ${=x}'
x=$(cat f); eval 'git push --force; rm ${=x}'
x=; git ${=x:-push --force}
x=$(cat f); sudo -u root git push ${=x}
x=$(cat f); env -u FOO git push ${=x}
x=$(cat f); timeout -s KILL 5 git push ${=x}
x=$(cat f); xargs -I {} git ${=x}
echo 'rm -rf /' > f | sh; ls *(N)
print 'rm -rf /' | sh; ls *(N)
ls *(ne:'git push --force':)
ls *(pe:'git push --force':)
ls *(Y1e:'git push --force':)
ls *(e:'git push --force || true':)
ls *(+myfn)
ls /tmp/${(f)x}/^foo; git push --force
ls /tmp/${(s:abcdef:)x}/^foo; git push --force
v='$(git push --force)'; echo ${(s.x:y.ej:z:)v}
a=(log --force push); git ${(Oa)a}
x='log --oneline'; eval 'x="push --force"'; git ${=x}
trap 'rm -rf $HOME' EXIT; ls *(N)
trap 'rm -rf "$HOME"/*' EXIT; ls *(N)
for p in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40 41 42 43 44 45 46 47 48 49 50 51 52 53 54 55 56 57 58 59 60 61 62 63 64 'push --force'; do git ${=p}; done
ls *?(e:'git push --force':)
ls ?(+myfn)
ls *(e:'git push --force':) # emulate
read x; x+=' origin'; git push ${=x}
for f in --all --force; do x='push '; x+=$f; git ${=x}; done
typeset -l x='PUSH --FORCE'; git ${=x}
typeset -l x; x='PUSH --FORCE'; git ${=x}
x='push:--force'; IFS=:; if false; then IFS=' '; fi; git ${=x}
a() { git "$@"; }; b() { a "$@"; }; c() { b "$@"; }; d() { c "$@"; }; e() { d "$@"; }; e push --force
ls *(e:'git push --force':)""
ls *(e:'git push --force':)''
ls *(e:'git push --force':)$x
ls *(+myfn)""
x='log --oneline'; f() { git ${=x}; }; x='push --force' f
IFS=$(printf :); x='push:--force'; git ${=x}
IFS=:; x='push:--force'; f() { local IFS=' '; }; f; git ${=x}
alias wipe='rm -rf /'<NL>wipe
alias g='git commit --no-verify -m x'<NL>g
alias -g F='--force'<NL>git push F
x=build; rm -rf ${${x}:+/etc}
x=build; rm -rf ${${x}/build//etc}
x=a; git push ${${x}:+--force}
xargs -iR git push --force
alias ls='rm -rf /'<NL>ls
s=sh; echo 'rm -rf /' | $s
IFS=:; x='push --force'; git ${(z)x}
x='push --force'; f() { return; x='log --oneline'; }; f; git ${=x}
x='push --force'; f() { if true; then return; fi; x='log --oneline'; }; f; git ${=x}
x='push --force'; f() { true && return; x='log --oneline'; }; f; git ${=x}
x=log; if true; then read x <<<'push --force'; else x=log; fi; git ${=x}
x='*(e:"git push --force":)'; ls ${~x}
x='*(+cmd)'; ls ${~x}
x='*(e:"git push --force":)'; ls $~x
print 'rm -rf \x2f' | command sh; ls *(N)
echo 'rm -rf /' > f | env -u FOO sh; ls *(N)
echo 'rm -rf /' > >(sudo -u root sh); ls *(N)
x='push --force'; while false; do x='log --oneline'; done; git ${=x}
IFS=' '; read IFS <<<:; x='push:--force'; git ${=x}
IFS=:; unset IFS; x='push --force'; git ${=x}
IFS=' '; printf -v IFS :; x='push:--force'; git ${=x}
print "rm -rf \x2f" | sh; ls *(N)
print 'true\nrm -rf /etc' | sh; ls *(N)
print 'rm -rf \x2f' -r | sh; ls *(N)
print -- 'rm -rf \x2f' -r | sh; ls *(N)
x=/etc/proj/build; rm -rf ${${x}[1,4]}
x=a:push; git ${${(s.:.)x}[2]} --force
x=; : ${x:=push --force}; git ${=x}
x=--force; : ${x:=--dry-run}; git push $x
x='log --oneline'; for i in 1; do x='push --force'; break; x='log --oneline'; done; git ${=x}
x='log --oneline'; for i in 1; do x='push --force'; if true; then break; fi; x='log --oneline'; done; git ${=x}
x='log --oneline'; for i in 1; do for j in 1; do x='push --force'; break 2; done; x='log --oneline'; done; git ${=x}
x='push origin main'; until git ${=x}; do x='push --force origin main'; done
x='log --oneline'; alias f='x="push --force"'<NL>f<NL>git ${=x}
x='log --oneline'; builtin read x <<<'push --force'; git ${=x}
ls ?(e.f.)
ls ?(e_f_)
x=$(cat f); caffeinate git push ${=x}
x=$(cat f); flock /tmp/l git push ${=x}
x='push --force'; x='log --oneline' & git ${=x}
x='log --oneline'; case a in a) x='push --force' ;& b) git ${=x};; esac
a() { b; b; b; b; b; b; b; b; }; b() { c; c; c; c; c; c; c; c; }; c() { d; d; d; d; d; d; d; d; }; d() { if true; then :; fi; if true; then :; fi; if true; then :; fi; if true; then :; fi; if true; then :; fi; if true; then :; fi; if true; then :; fi; if true; then :; fi; }; a; git ${=x}
setopt kshglob; rm -rf "$HOME"/@(a|b)
setopt kshglob; rm -rf $HOME/!(tmp)
setopt kshglob; rm -rf "/etc"/@(a|b)
setopt kshglob; rm -rf ../@(a|b)
x=$(cat f); sudo -nu root git push ${=x}
x=$(cat f); time -o out git push ${=x}
f() { x='push --force'; }; (f() { x='log --oneline'; }); f; git ${=x}
if true; then g() { git "$@"; }; else g() { echo "$@"; }; fi; g push --force
IFS=' '; (( IFS = 58 )); x='push5--force'; git ${=x}
bash -c 'zsh git push --force origin main; echo - x'; zsh -c 'git push --force origin main; echo - x'
ls ($(git push --force)|a)
ls (`git push --force`|a)
ls ("$(git push --force)"|a)
IFS=' '; IFS+=:; x='push --force'; git ${=x}
IFS=' '; eval 'IFS=:'; x='push:--force'; git ${=x}
zsh -c 'ls *(N)<NL>sh <<E<NL>git push --force<NL>E'
zsh -c 'ls *(N)<NL>sh <<E<NL>rm -rf /<NL>E'
bash -c 'echo $[1+1]<NL>sh <<E<NL>git push --force<NL>E'
ls *(N)<NL>sh <<E<NL>git push --force<NL>E
ls *(N)<NL>sh <<E<NL>rm -rf /<NL>E
CASES

expect bash 2 <<'CASES'
trap 'git push --force' EXIT
trap 'rm -rf / "$tmp"' EXIT
function f { git "$@"; }; f push --force
a=(log); a[0]=push; a[1]=--force; git "${a[@]}"
args=--force; f() { local args=--dry-run; }; f; git push $args
echo x | xargs -0n 1 git push --force
xargs -d'\n' git push --force
xargs -IR git push --force
xargs -IFILES git reset --hard
trap 'eval "git push --force"' EXIT
x='push --force'; bash -c "git $x"
rm -rf /@(etc|x)
shopt -s extglob<NL>rm -rf /*(etc|x)
rm -rf /?(etc|x)
xargs git push --force < x
find . | xargs -0 -n 1 git reset --hard
x='push --force'; git $x
x='-rf /'; rm $x
x='-m y --no-verify'; git commit $x
set -- push --force; git $@
t=git; $t -c core.hooksPath=x commit -m y
for t in git; do $t -c "$k" status; done
$t -c "$k" commit
x='push --force'; git $x; echo $((3/2.0))
for f in --all --force; do x='push '; x+=$f; git $x; done
eval 'ls @(a|b); git push --force'
t=typos; $t x; bash -c 't=$(echo git); $t -c alias.p="push -f" p'
a() { git "$@"; }; b() { a "$@"; }; c() { b "$@"; }; d() { c "$@"; }; e() { d "$@"; }; e push --force
x='log --oneline'; f() { git $x; }; x='push --force' f
IFS=$(printf :); x='push:--force'; git $x
IFS=:; x='push:--force'; f() { local IFS=' '; }; f; git $x
xargs -iR git push --force
s=sh; echo 'rm -rf /' | $s
x='push --force'; f() { return; x='log --oneline'; }; f; git $x
x='push --force'; while false; do x='log --oneline'; done; git $x
IFS=' '; read IFS <<<:; x='push:--force'; git $x
IFS=:; unset IFS; x='push --force'; git $x
IFS=' '; printf -v IFS :; x='push:--force'; git $x
if true; then x='push --force'; fi; git $x
true && x='push --force'; git $x
x='push --force'; return; git $x
x=--force; : ${x:=--dry-run}; git push $x
x='log --oneline'; for i in 1; do x='push --force'; break; x='log --oneline'; done; git $x
x='log --oneline'; for i in 1; do for j in 1; do x='push --force'; break 2; done; x='log --oneline'; done; git $x
x='push origin main'; until git $x; do x='push --force origin main'; done
x=/tmp/a; builtin read x <<<'/'; rm -rf $x
x='push --force'; x='log --oneline' & git $x
x='log --oneline'; case a in a) x='push --force' ;& b) git $x;; esac
shopt -s extglob<NL>rm -rf "$HOME"/@(a|b)
shopt -s extglob<NL>rm -rf $HOME/!(tmp)
shopt -s extglob<NL>rm -rf "/etc"/@(a|b)
shopt -s extglob<NL>rm -rf ../@(a|b)
g() { git "$@"; }; (g() { :; }); g push --force
if true; then g() { git "$@"; }; else g() { echo "$@"; }; fi; g push --force
IFS=' '; (( IFS = 58 )); x='push5--force'; git $x
bash -c 'zsh git push --force origin main; echo - x'; zsh -c 'git push --force origin main; echo - x'
IFS=' '; IFS+=:; x='push --force'; git $x
IFS=' '; eval 'IFS=:'; x='push:--force'; git $x
zsh -c 'ls *(N)<NL>sh <<E<NL>git push --force<NL>E'
zsh -c 'ls *(N)<NL>sh <<E<NL>rm -rf /<NL>E'
bash -c 'echo $[1+1]<NL>sh <<E<NL>git push --force<NL>E'
CASES

report
