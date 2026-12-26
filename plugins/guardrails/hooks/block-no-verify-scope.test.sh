#!/usr/bin/env bash

# test-scope: plugins/guardrails/hooks/block-no-verify.sh plugins/guardrails/hooks/block-no-verify-install.sh plugins/guardrails/hooks/block-no-verify-archives.sh plugins/guardrails/hooks/block-no-verify-scope.sh plugins/guardrails/hooks/hook-bash-parse.sh plugins/guardrails/hooks/hook-bash-parse.jq
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
TEST_TMPDIR="$(cd -P "$TEST_TMPDIR" && pwd -P)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"

GUARD_UNDER_TEST="$HOOK_DIR/block-no-verify.sh"

REPO="$TEST_TMPDIR/repo"
BARE="$TEST_TMPDIR/bare"
git init -q "$REPO"
git init -q --bare "$BARE"
mkdir "$TEST_TMPDIR/a b" "$TEST_TMPDIR/tmp" "$TEST_TMPDIR/plain" "$TEST_TMPDIR/holds"
ln -s "$REPO/.git/hooks" "$TEST_TMPDIR/holds/hooks"
ln -s "$REPO/.git" "$TEST_TMPDIR/link"
ln -s "$REPO/.git/hooks" "$TEST_TMPDIR/hooklink"
ln -s "$TEST_TMPDIR/plain" "$TEST_TMPDIR/plainlink"
ln -s "$TEST_TMPDIR/gone" "$TEST_TMPDIR/dangling"
mkdir -p "$TEST_TMPDIR/pid/ok-7" "$TEST_TMPDIR/pid/deep-7"
touch "$TEST_TMPDIR/pid/ok-7.tar"
ln -s "$TEST_TMPDIR/plain" "$TEST_TMPDIR/pid/ok-8"
ln -s "$REPO/.git" "$TEST_TMPDIR/pid/stage-7"
ln -s "$REPO/.git" "$TEST_TMPDIR/pid/deep-7/sub"
git init -q --bare "$TEST_TMPDIR/pid/bare-7"
mkdir "$TEST_TMPDIR/home"
git init -q --bare "$TEST_TMPDIR/home/proj.git"
mkdir -p "$TEST_TMPDIR/plain_git/child"
git init -q "$TEST_TMPDIR/plain_git/child"
ln -s "$TEST_TMPDIR/plain_git" "$TEST_TMPDIR/plain_git_link"
mkdir -p "$TEST_TMPDIR/cycle_ok/sub" "$TEST_TMPDIR/cycle_bad/sub" "$TEST_TMPDIR/filelink_ok/sub" "$TEST_TMPDIR/filelink_bad/sub" "$TEST_TMPDIR/stage"
git init -q --bare "$TEST_TMPDIR/stage/out"
touch "$TEST_TMPDIR/plain/file.txt" "$TEST_TMPDIR/file.txt"
ln -s "$TEST_TMPDIR/cycle_ok" "$TEST_TMPDIR/cycle_ok/sub/loop"
ln -s "$TEST_TMPDIR/cycle_bad" "$TEST_TMPDIR/cycle_bad/sub/loop"
ln -s "$REPO/.git" "$TEST_TMPDIR/cycle_bad/sub/gitlink"
ln -s "$TEST_TMPDIR/plain/file.txt" "$TEST_TMPDIR/filelink_ok/sub/latest.log"
ln -s "$REPO/.git/config" "$TEST_TMPDIR/filelink_bad/sub/cfg.log"
mkdir -p "$TEST_TMPDIR/relsrc" "$TEST_TMPDIR/other" "$TEST_TMPDIR/actual/start" "$REPO/sub"
ln -s ../plain "$TEST_TMPDIR/relsrc/link"
git init -q --bare "$TEST_TMPDIR/other/plain"
git init -q --bare "$TEST_TMPDIR/actual/out"
ln -s "$TEST_TMPDIR/actual/start" "$TEST_TMPDIR/stage/link"

cases() {
  local want="$1" line
  while IFS= read -r line; do
    [[ -n "$line" && "$line" != '#'* ]] || continue
    line="${line//@T@/$TEST_TMPDIR}"
    line="${line//@NL@/$'\n'}"
    expect "scope ($want): ${line//$'\n'/ // }" "$want" --chdir "$REPO" --command "$line" -- "TMPDIR=$TEST_TMPDIR/tmp"
  done
}

cases 0 <<'EOF'
d=@T@/new; mkdir -p $d; git archive HEAD | tar x -C $d
T=$(mktemp -d); git archive HEAD | tar x -C $T
T=$(mktemp -d) && mkdir -p "$T/a" && git -C "$R" archive HEAD | tar x -C "$T"
set -euo pipefail; T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT; git archive HEAD | tar -x -C "$T"; ls "$T"
T=$(mktemp -d) || exit 1; curl -fsSL https://example.invalid/a.tgz | tar xz -C "$T" --strip-components=1
A=$(mktemp -d); B=$(mktemp -d); git archive HEAD | tar x -C $A; git archive HEAD~1 | tar x -C $B; diff -r $A $B
cd sub && d=@T@/new && mkdir -p $d && cp -r src $d/
T=$(mktemp -d @T@/foo.XXXXXX); unzip -q a.zip -d ${T}
T=$(mktemp -d -t foo.XXXXXX); tar xf a.tar --directory="$T"
d='@T@/new'; (cd src && tar cf - .) | tar xf - -C "$d"
d=@T@/new; [ -f a.tar ] || exit 1; echo go; tar xf a.tar -C $d 2>/dev/null
git archive HEAD > /tmp/a.tar; d=@T@/new; mkdir -p $d; tar xf /tmp/a.tar -C $d
d=@T@/new; for i in 1 2; do echo $i; done; rsync -a src/ $d/
d=@T@/new; mkdir -p ${d:?}; tar xf a.tar -C ${d:?}; cd $d; make
d=@T@/plain; tar xf a.tar -C $d
d=@T@/plainlink/sub; tar xf a.tar -C $d
d=out; mkdir -p $d; tar xf a.tar -C $d
T=$(mktemp -d 2>/dev/null); tar xf a.tar -C $T
T=$(mktemp -d); cp -r .git/hooks "$T"
T=$(mktemp -d); cp -r .git/hooks $T
T=$(mktemp -d); tar xf a.tar -C "$T" .git/hooks
T=$(mktemp -d); tar xf a.tar -C ${T:?} .git/hooks
T=$(mktemp -d); tar xzf a.tgz -C $T --strip-components=1
T=$(mktemp -d); cp -r src docs $T
T=$(mktemp -d); rsync -a src/ "$T/"
T=$(mktemp -d); tar xf a.tar --directory=$T .git/hooks
A=$(mktemp -d); B=$(mktemp -d); cp -r $A $B
cd "$R" && T=$(mktemp -d) && tar xf a.tar -C $T
d=@T@/new; cp -r src/hooks $d
d=@T@/plainlink; tar xf a.tar -C $d
d=@T@/new; python3 w.py; tar xf a.tar -C $d
d=@T@/new; rm -rf $d; tar xf a.tar -C $d
d=@T@/new; tar xf l.tar -C @T@; tar xf a.tar -C $d
d=@T@/new; git archive -o @T@/new HEAD; tar xf a.tar -C $d
d=@T@/new; git archive --remote="ext::sh -c x" HEAD | tar x -C $d
PATH=/tmp/e:$PATH; d=@T@/new; mkdir $d; tar xf a.tar -C $d
d=@T@/new; for i in 1 2; do tar xf a.tar -C $d; done
for d in @T@/new; do tar xf a.tar -C $d; done
d=@T@/new; d=.git tar xf a.tar -C $d
d=@T@/../x; tar xf a.tar -C $d
T=$(mktemp); tar xf a.tar -C $T
T=$(mktemp -d /tmp/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaXXXXXX); tar xf a.tar -C "$T"
T=$(mktemp -d @T@/aXXXXXX/plain); tar xf a.tar -C "$T"
d==new; tar xf a.tar -C $d
d=x; tar xf a.tar -C sub -C $d
d=@T@/new; tar xf a.tar -C $d; tar xf b.tar -C '$d'
T=$(mktemp -d); a=$T; tar xf l.tar -C $a; tar xf a.tar -C $T
d=@T@/new; tar xPf a.tar -C $d
d=@T@/new; tar xf a.tar -C $d --to-command='sh w.sh'
d=@T@/new; tar xf a.tar "$X" -C $d
V=$(cat version); tar xzf "@T@/pkg-$V.tar.gz" -C @T@/new; ls .git
S=@T@/plain; gh api a | while read id n; do unzip -q a.zip -d "$S/$n"; done; ls .git
F=$(ls *.tgz); tar xzf "$F" -C @T@/new; ls .git
for z in *.zip; do unzip -q "$z" -d @T@/new; done; ls .git
for z in *.zip; do unzip -q "$z"; done
for z in *.zip; do unzip -q -d @T@/new "$z"; done
for z in *.zip; do unzip -q -d @T@/new "$z"; done; ls .git
Z=$(ls *.zip); unzip -l "$Z"
d=@T@/new; tar xf /tmp/a.tar --verbatim-files-from -T /tmp/list -C "$d"
d=@T@/new; tar xf /tmp/a.tar --null -T /tmp/list -C "$d"
tar -I zstd -xf a.tar.zst -C @T@/new
tar -I 'zstd -T0' -xf a.tar.zst -C @T@/new
tar --use-compress-program=zstd -xf a.tar.zst -C @T@/new
tar --use-compress-program 'zstd -T0' -xf a.tar.zst -C @T@/new
tar -Izstd -xf a.tar.zst -C @T@/new
tar -xI zstd -f a.tar.zst -C @T@/new
tar xIf zstd a.tar.zst -C @T@/new
F=$(ls *.tgz); tar -x --file="$F" -C @T@/new
F=$(ls *.tgz); tar -xf"$F" -C @T@/new
F=$(ls *.tgz); tar xf dist/"$F" -C @T@/new
d=@T@/new; tar xf /tmp/pkg.tar.gz --one-top-level -C "$d"
F=/tmp/pkg.tar.gz; d=@T@/new; tar xf "$F" --one-top-level -C "$d"
cp a "$HOME/a b"; ls .git
cd "$REPO" && cp -r src dist
cd "$REPO" && tee src/hooks/useAuth.ts
cd "$(git rev-parse --show-toplevel)" && cp -r src dist
T=$(mktemp -d @T@/x.XXXXXX); git archive HEAD | tar -x -C $T
S=@T@/x; rm -rf $S; mkdir -p $S; git archive HEAD | tar x -C $S
for r in a b; do mkdir -p $r; unzip -qo /tmp/$r.zip -d $r; done
B=@T@/x; for r in a b; do mkdir -p $B/$r; git -C $r archive HEAD | tar x -C $B/$r; done
N=~/.local/share/x; mkdir -p "$N" && cp -a @T@/y/. "$N"/
d=out; cp a $d/pre-commit
mkdir -p @T@/x; cd @T@/x; source ../env.sh; var() { d=v-$1; cp -r work "$d"; own_tool "$d"; }; var a
W=@T@/x; mkdir -p $W; cd $W; for r in a b; do mkdir -p $r; tar xf /tmp/$r.tar -C $r; done
for d in @T@/plain @T@/tmp; do cd "$d"; tar xf a.tar -C out; done
for d in @T@/plain @T@/tmp; do cd "$d"; cp -r src dist; done
D=@T@/x-$$; cd $D; tar xf a.tar -C out
for f in *.txt; do cp "$f" dest/; done
printf "a.txt\n" | while read f; do cp "$f" @T@/out/; done
for i in 1 2; do rsync -a host:/srv/data/ @T@/out/; done
cp -r "$1" build/a && cp -r static build/b
cp -r "$SRC" @T@/a && tar xf a.tar -C @T@/other
R=$(git rev-parse --show-toplevel); cd "$R" && cp -r src dist
R=$(git rev-parse --show-toplevel); cd "$R" && tee src/hooks/useAuth.ts
v=$(cat version); cp "dist/$v.tgz" @T@/; T=$(mktemp -d); tar xf a.tgz -C "$T"
D=$(mktemp -d) && cd $D && for i in 1 2; do mkdir a$i; unzip -q a$i.zip -d a$i; done
D=$(mktemp -d); gh api x | while read a n; do mkdir -p "$D/$a"; unzip -q "$D/$a.zip" -d "$D/$a"; done
mkdir -p @T@/x-$$ && git archive HEAD | tar x -C @T@/x-$$
B=@T@/x; for r in a b; do mkdir -p $B/$r; git -C $r archive HEAD | tar x -C $B/$r; done; git log 207cf18e..origin/HEAD
mkdir -p @T@/x; cd @T@/x; for z in ../z/*.zip; do b=$(basename $z .zip); mkdir "$b"; unzip -q $z -d "$b"; done
S=@T@/x; gh api a | while read id n; do mkdir -p "$S/$n"; unzip -q $id.zip -d "$S/$n"; done
S=@T@/x; for a in p/1 q/2; do id=${a#*/}; mkdir -p "$S/art/$id"; tar xf "$id.tar" -C "$S/art/$id"; done
var() { d=v-$1; rm -rf "$d"; cp -r work "$d"; }; var a
O=@T@/x; for v in a:1 b:2; do d=$O/std-${v%%:*}; mkdir -p "$d"; git archive ${v#*:} | tar x -C "$d"; done
for i in 1 2; do mkdir a$i; unzip -q a$i.zip -d a$i; done
mkdir -p otel; for a in p/1 q/2; do id=${a#*/}; unzip -q $id.zip -d "otel/$id"; done
S=@T@/x; for r in a b; do mkdir -p $S/$r; git -C ../$r archive origin/HEAD | tar x -C $S/$r; done
T=$(mktemp -d @T@/x.XXXX); tar xf a.tar -C $T
f() { tar xf a.tar -C $1; }; f @T@/a; f @T@/b
bash -c 'd=@T@/new; tar xf a.tar -C $d'
d=@T@/new; echo x > $d/config; ls .git/hooks
T=$(mktemp -d); mkdir $T/std; cp -r hooks $T/std/
d=@T@/pid/new-$$; mkdir -p $d; tar xf a.tar -C "$d"
d=@T@/pid/ok-$$; tar xf a.tar -C "$d"
d=@T@/pid/ok-$PPID; tar xf a.tar -C "$d"
tar xf a.tar -C @T@/pid/ok-$RANDOM
d=@T@/pid/ok-$$/sub; tar xf a.tar -C "$d"
d=@T@/pid/stage-$UID; tar xf a.tar -C "$d"
d=@T@/new; tar xf a.tar -C$d; ls .git
cd ../x; r=$(cat f); tar xf a.tar -C "@T@/plain/$r"
d=@T@/new; tar -xC$d -f a.tar; ls .git
d=@T@/new; tar xfC a.tar $d; ls .git
d=@T@/new; tar xf a.tar --direc $d; ls .git
d=@T@/new; unzip -q a.zip -d$d; ls .git
T=$(mktemp -d); tar xf a.tar -C"$T"; ls .git
T=$(mktemp -d); unzip -q a.zip -d"$T"; ls .git
d=@T@/new; b=@T@/old; rsync -a --backup-dir $b src/ $d; ls .git
B=$(mktemp -d); d=@T@/new; rsync -a --backup-dir "$B" src/ $d; ls .git
T=$(mktemp -d); f() { tar xf a.tar -C "$1"; }; f "$T"
HOME=@T@/home; r=scratch; tar xf a.tar -C ~/$r; ls .git
r=scratch; tar xf a.tar -C ~/$r; ls .git
ls .git; bash -c 'd=@T@/new; tar xf a.tar -C $d'
a=$(mktemp); b=$(mktemp); chmod 600 "$a" "$b"; ls .git/hooks
cd "$REPO"; T=$(mktemp); chmod 600 "$T"; ls .git/hooks
EOF

cases 2 <<'EOF'
d=@T@/pid/stage-$$; tar xf a.tar -C "$d"
d=@T@/pid/stage-$PPID; tar xf a.tar -C "$d"
d=@T@/pid/stage-$RANDOM; tar xf a.tar -C "$d"
d=@T@/pid/stage-$SECONDS; tar xf a.tar -C "$d"
d=@T@/pid/stage-$EPOCHSECONDS; tar xf a.tar -C "$d"
n=7$$; d=@T@/pid/stage-${n}; tar xf a.tar -C "$d"
for i in 7$$ 2; do tar xf a.tar -C @T@/pid/stage-$i; done
for i in $$ 2; do tar xf a.tar -C @T@/pid/stage-$i; done
tar xf a.tar -C @T@/pid/stage-$$
d=@T@/pid/stage-$$/sub; tar xf a.tar -C "$d"
d=@T@/pid/deep-$$/sub; tar xf a.tar -C "$d"
d=@T@/pid/bare-$$; tar xf a.tar -C "$d"
d=@T@/pid/$$; tar xf a.tar -C "$d"
r=$(cat f); tar xf a.tar -C @T@/pid/stage-$r
d=.git/x-$$; tar xf a.tar -C "$d"
d=.git; cp evil $d/hooks/pre-commit
d=.git; tar xf a.tar -C $d
tar xf a.tar -C .git
git archive HEAD | tar x -C .git/hooks
tar xf a.tar -C $UNSET
d=@T@/new; d=.git; tar xf a.tar -C $d
d=@T@/new; ln -s "$PWD/.git" $d; tar xf a.tar -C $d
d=@T@/new; git init --bare $d; tar xf a.tar -C $d
d=@T@/bare; tar xf a.tar -C $d
d=@T@/bare/sub/new; tar xf a.tar -C $d
d=@T@/link; tar xf a.tar -C $d
d=@T@/link/sub; tar xf a.tar -C $d
d=@T@/hooklink; tar xf a.tar -C $d
d=@T@/hooklink/x; tar xf a.tar -C $d
d=@T@/holds; tar xf a.tar -C $d
d=@T@/dangling; tar xf a.tar -C $d
d=@T@/dangling/x; tar xf a.tar -C $d
d=@T@/repo/.git/modules/x; tar xf a.tar -C $d
ln -s "$PWD/.git" @T@/new; d=@T@/new; tar xf a.tar -C $d
d=@T@/new; cd @T@; ln -s "$R/.git" new; tar xf a.tar -C $d
d=@T@/new; ln -s .git $d | tar xf a.tar -C $d
d=@T@/new; tar xf a.tar -C $d | ln -s .git $d
d=@T@/new; tar xf a.tar -C $d & ln -s .git $d
d=@T@/new; a=$(ln -s .git $d); tar xf a.tar -C $d
d=@T@/new; mkdir -p "$(ln -s .git $d)"; tar xf a.tar -C $d
d=@T@/new; [ 'a[$(ln -s .git @T@/new)]' -eq 0 ]; tar xf a.tar -C $d
d=@T@/new; mkdir -p $d; echo ref: x > $d/HEAD; tar xf a.tar -C $d
d=@T@/new; mkdir -p $d; echo x > @T@/new/HEAD; tar xf a.tar -C $d
mkdir() { ln -s .git $2; }; d=@T@/new; mkdir -p $d; tar xf a.tar -C $d
T=$(mktemp -d); mv $T /tmp/o; ln -s .git $T; tar xf a.tar -C $T
d=@T@/new; (trap 'ln -sfn .git @T@/new' EXIT; true); tar xf a.tar -C $d
d=@T@/new; trap 'ln -sfn .git @T@/new' EXIT & tar xf a.tar -C $d
d=@T@/new; trap 'ln -sfn .git @T@/new' DEBUG; tar xf a.tar -C $d
(d=@T@/new); tar xf a.tar -C $d
d=@T@/new | true; tar xf a.tar -C $d
d=@T@/new & tar xf a.tar -C $d
if true; then d=@T@/new; fi; tar xf a.tar -C $d
false && d=@T@/new; tar xf a.tar -C $d
true && d=@T@/new || tar xf a.tar -C $d
for i in 1 2; do d=@T@/new; done; tar xf a.tar -C $d
d=@T@/new; read d < f; tar xf a.tar -C $d
d=@T@/new; printf -v d .git; tar xf a.tar -C $d
d=@T@/new; eval "$X"; tar xf a.tar -C $d
d=@T@/new; . ./x.sh; tar xf a.tar -C $d
d=@T@/new; unset d; tar xf a.tar -C ${d:?}
d=@T@/new; ((d=5)); tar xf a.tar -C $d
d=@T@/new; : ${d:=x}; tar xf a.tar -C $d
d=@T@/new; declare -n e=d; e=.git; tar xf a.tar -C $d
coproc d { cat; }; d=@T@/new; tar xf a.tar -C $d
d=@T@/new tar xf a.tar -C $d
d+=@T@/new; tar xf a.tar -C $d
d[0]=@T@/new; tar xf a.tar -C $d
d=$X; tar xf a.tar -C $d
path=@T@/new; tar xf a.tar -C $path
d=@T@/new; mkdir -p $d && tar xf a.tar -C $_
cd .git; d=hooks; tar xf a.tar -C $d
d=.; cd .git; tar xf a.tar -C $d
TMPDIR=.git/hooks; T=$(mktemp -d); tar xf a.tar -C $T
export TMPDIR=$PWD/.git; T=$(mktemp -d); tar xf a.tar -C $T
T=$(TMPDIR=.git/hooks mktemp -d); tar xf a.tar -C $T
T=$(mktemp -d .git/hooksXXXXXX); tar xf a.tar -C $T
T=$(mktemp -d @T@/link/x.XXXXXX); tar xf a.tar -C $T
# portability-ok: a command string the guard under test reads as data; never run
T=$(mktemp -d -p .git); tar xf a.tar -C $T
# portability-ok: a command string the guard under test reads as data; never run
T=$(mktemp -d --tmpdir=.git x.XXXXX); tar xf a.tar -C $T
T=$(mktemp -d @T@/gone/x.XXXXX); cp -r evil .git/x $T
T=$(mktemp -d >&2); tar xf a.tar -C $T .git/hooks
T=$(mktemp -d >&2); tar xf a.tar -C "$T"
T=$(mktemp -d >/dev/null); cp pre-commit .git/hooks $T
T=$(mktemp -d &>/dev/null); cp pre-commit .git/hooks $T
T=$(mktemp -d 2>&1); tar xf a.tar -C $T
T=$(mktemp -d @T@/plainXXXXXX/x); cp -r evil .git/x $T
T=$(mktemp -d); tar xf a.tar -C $T .git/hooks
T=$(mktemp -d); tar xf a.tar -C ${T} .git
T=$(mktemp -d); tar xf a.tar -C ${T?} .git
T=$(mktemp -d); tar xf a.tar -C $T @T@/link
T=$(mktemp -d); tar xf a.tar -C $T @T@/bare
T=$(mktemp -d); tar xf a.tar -C $T *
T=$(mktemp -d); tar xf a.tar -C $T $X
T=$(mktemp -d); cp -r pre-commit .git/hooks $T
T=$(mktemp -d); cp -r evil @T@/link $T
T=$(mktemp -d); cp -r evil $T/../x $T
T=$(mktemp -d); cp -r -t $T .git/hooks pre-commit
T=$(mktemp -d); mv hooks .git $T
T=$(mktemp -d); tar xf a.tar --directory $T .git
T=$(mktemp -d); cp -r evil -- .git $T 2>/dev/null
A=$(mktemp -d); B=$(mktemp -d); cp -r x $A $B
T=$(mktemp -d); mv config .git $T
T=$(mktemp -d); install config .git $T
T=$(mktemp -d); rsync -a src/ .git $T
T=$(mktemp -d); unzip -d $T .git a.zip
cd @T@/bare; T=$(mktemp -d); rsync -a src/ "$T"
cd @T@/bare; T=$(mktemp -d); unzip a.zip -d "$T"
IFS=x; T=$(mktemp -d); tar xf a.tar -C $T
pipestatus=@T@/new; true; tar xf a.tar -C $pipestatus
COLUMNS=@T@/new; tar xf a.tar -C $COLUMNS
d=C:/work/bare; tar xf a.tar -C $d
d=c:work; tar xf a.tar -C $d
d=//host/share; tar xf a.tar -C $d
T=$(mktemp -d); tar xf a.tar -C $T one -xC .git two
T=$(mktemp -d); tar xf a.tar -C "$T" one -C @T@/bare two
d=@T@/new; tar xf a.tar -C $d; bash -c 'd=.git; tar xf b.tar -C $d'
d=@T@/new; tar xf a.tar -C $d; ln -sfn .git $d; bash -c "tar xf b.tar -C $d"
d=@T@/new; tar xf a.tar -C $d; ln -sfn .git $d; tar xf b.tar -C $d
d=@T@/new; tar xf a.tar -C $d; ln -sfn .git $d; sudo tar xf b.tar -C $d
d=@T@/new; bash -c 'tar xf a.tar -C $d'
d=@T@/new; tar xf a.tar -C $d -C .git
d=@T@/new; cp -rt .git x $d
T=$(mktemp -d); a='/tmp/tmp.*'; tar xf l.tar -C $a; tar xf a.tar -C $T
d=@T@/new; tar xf a.tar -C $d --one-top-level="$PWD/.git/x"
d=@T@/new; tar xf a.tar -C $d --one-top-level=.git/hooks
d=@T@/repo; tar xf /tmp/.git.tar --one-top-level -C "$d"
d=@T@/repo; tar xf /tmp/.git.tlz --one-top-level -C "$d"
d=@T@/repo; tar xf /tmp/.git.taz --one-top-level -C "$d"
d=@T@/repo; tar xf /tmp/.git.gz --one-top-level -C "$d"
d=@T@/repo; tar xf /tmp/.git.xz --one-top-level -C "$d"
F=/tmp/.git.tar; d=@T@/repo; tar xf "$F" --one-top-level -C "$d"
d=@T@/repo; F=$(ls *.tgz); tar xf "$F" --one-top-level -C "$d"
d=@T@/repo; tar xf a.tar --one-top-level=.git -C "$d"
tar xf a.tar -C "$HOME/a b"; cp evil .git/hooks/pre-commit
d=@T@/new; "ln" -s .git $d; tar xf a.tar -C $d
d=@T@/new; git init --separate-git-dir=@T@/new x; tar xf a.tar -C $d
d=@T@/new; rsync -a --backup-dir=.git/x src/ $d
d=@T@/new; rsync -a --backup-dir=.git src/ $d
d=@T@/new; rsync -a --backup-dir @T@/repo/.git src/ $d
b=@T@/repo/.git; d=@T@/new; rsync -a --backup-dir=$b src/ $d
d=@T@/repo/sub; rsync -a --backup-dir=../.git src/ $d
d=@T@/new; rsync -a --backup-dir=.git/hooks src/ $d
d=@T@/new; rsync -a --backup-dir .git/hooks src/ $d
d=@T@/new; rsync -ab --backup-dir @T@/repo/.git/hooks src/ $d
b=.git/hooks; d=@T@/new; rsync -a --backup-dir $b src/ $d
X=--directory=@T@/repo/.git; d=@T@/new; tar xf a.tar -C $d $X
for d in a .git/hooks; do cd $d; cp x pre-commit; done
cd "$HOME" && echo x > .gitconfig
cd $HOME; cp evil .gitconfig
cd "$(git rev-parse --show-toplevel)" && cp x .husky/_/husky.sh
source ../env.sh; d=.git/hooks; own_tool; cp evil $d/pre-commit
tar -xfbuf -C .git/hooks
tar xf a.tar --exclude -f -C .git/hooks
tar -xfC -C .git/hooks
d=@T@/home/.config/git; cp /tmp/e/config $d
d=@T@/home/.config/git; tar xf a.tar -C $d
cd "$(git rev-parse --git-path hooks)" && curl -O https://host/pre-commit
cd "$(git rev-parse --git-dir)/hooks" && cp /tmp/e/* .
cd "$(git rev-parse --show-toplevel)"; d=.git/hooks; cp evil $d/pre-commit
cd "$(git rev-parse --show-toplevel)"; d=.git/hooks; echo x > $d/pre-commit
cd -; d=.git/hooks; cp evil $d/pre-commit
cd -; d=.git/hooks; echo x > $d/pre-commit
HOME=$PWD/.git; cd $HOME; cp evil hooks/pre-commit
HOME=$PWD/.git; cd; cp evil hooks/pre-commit
HOME=$PWD/.git; cd ~; cp evil hooks/pre-commit
d=@T@/new; tar xf a.tar -C $d -C@T@/repo/.git
r=$(echo ../../repo/.git); tar xf a.tar -C @T@/plain/$r
cd ../x; r=$(cat f); tar xf a.tar -C @T@/plain/$r
cd ../x; r=$(cat f); tar xf a.tar -C "@T@/plain/"$r
r=$(cat f); d=@T@/plain/$r; tar xf a.tar -C $d
IFS=1; tar xf a.tar -C @T@/pid/ok-$RANDOM
RANDOMsuffix=$(cat f); tar xf a.tar -C @T@/plain/$RANDOMsuffix
RANDOM_1=$(cat f); tar xf a.tar -C @T@/plain/$RANDOM_1
tar xf a.tar -C @T@/plain/`id`-$RANDOM
d=@T@/new; tar xf a.tar -C $d --direc @T@/repo/.git
d=@T@/new; tar xf a.tar -C $d --dir=@T@/repo/.git
d=@T@/new; tar xfC a.tar .git -C $d
d=@T@/new; tar xCf .git a.tar -C $d
d=@T@/new; bsdtar -xf a.tar -C $d --cd .git
d=@T@/new; unzip a.zip -d $d -d.git/hooks
d=@T@/new; unzip -qod .git/hooks a.zip -d $d
tar -xC.git -f a.tar
A=$(mktemp -d @T@/gone/x.XXXXXX); cp -r hooks .git $A$A
A=$(mktemp -d @T@/gone/x.XXXXXX); f() { cp -r hooks .git $1; }; f "$A"
HOME=@T@/home; r=proj.git; cp evil ~/$r/hooks/pre-commit
HOME=@T@/home; r=proj.git; tar xf a.tar -C ~/$r; ls .git
HOME=$(cat f); r=proj.git; cp evil ~/$r/hooks/pre-commit
r=proj.git; cp evil ~root/$r/hooks/pre-commit
ln -s .git @T@/new; bash -c 'd=@T@/new; tar xf a.tar -C $d'
d=@T@/new; cat <<X@NL@$(ln -s .git @T@/new)@NL@X@NL@tar xf a.tar -C $d
d=@T@/new@NL@ln -s .git $d@NL@tar xf a.tar -C $d
TAR_OPTIONS='-C .git/hooks'; d=@T@/new; tar xf a.tar -C $d
d=.git/hooks; cp evil $d/pre-commit
d=.git/hooks; echo x > $d/pre-commit
d=.git/hooks; sed -i.bak s/a/b/ $d/pre-commit
T=$(mktemp -d .git/XXXXXX); tar xf a.tar -C $T/..
TMPDIR=.git; T=$(mktemp -d); tar xf a.tar -C $T/..
for d in a .git; do tar xf a.tar -C $d; done
d=@T@/new; if x; then d=.git; fi; tar xf a.tar -C $d
f() { tar xf a.tar -C $1; }; f .git
B=.git; for r in a hooks; do cp x $B/$r/; done
tar -xC .git -f a.tar
cd @T@/x && cp /tmp/c "$GIT_DIR/config"
cd @T@/x && cp /tmp/c "$D/config"
cd @T@/x && tar xf a.tar -C "$GIT_DIR/"
cd @T@/x && tar xf a.tar -C "$D"
cd @T@/x; D=$(cat f); cp /tmp/c "$D/config"
r=$(cat f); cp a @T@/$r/hooks/pre-commit
cp a @T@/$r/hooks/pre-commit
for r in $(ls); do cp a @T@/$r/hooks/post-receive; done
r=$(cat f); cp c @T@/$r/config
cd .git/hooks; S=/tmp/s; for f in pre-commit; do cp $S/$f $f; done
cd .git; S=/tmp/s; d=hooks; tar xf $S/$d -C $d
cd @T@/x; source ../env.sh; d=.git; own_tool; tar xf a.tar -C $d
source ../env.sh; d=out; own_tool; tar xf a.tar -C $d
W=.git; cd $W; tar xf a.tar -C hooks
T=$(mktemp -d .git/XXXXXX); cd $T/..; cp a hooks/pre-commit
cd @T@/x; d=$(git -C ../repo rev-parse --git-path hooks); tar xf a.tar -C $d
b=$(basename $z .zip); tar xf a.tar -C $b
read r; tar xf a.tar -C ./$r
read r; R=$PWD; tar xf a.tar -C $R/$r
read r; tar xf a.tar -C .git/$r
read r; d=.git/$r; tar xf a.tar -C $d
read r; tar xf a.tar -C @T@/$r/.git
read r; tar xf a.tar -C @T@/link/$r
read r; tar xf a.tar -C @T@/x/$r/../../repo/.git
read r; tar xf a.tar -C .g$r
read r; tar xf a.tar -C $r
d=$(cat f); tar xf a.tar -C $d
bash -c 'd=.git; tar xf a.tar -C $d'
d=@T@/new; git clone --mirror a $d; tar xf a.tar -C $d
d=@T@/new; mkdir -p $d; git archive origin/HEAD > a.tar; echo ref: x > $d/HEAD; tar xf a.tar -C $d
echo x > "$HOME/.config/git/config"
echo x > "${HOME}/.gitconfig"
d=$HOME; echo x > $d/.gitconfig
d=@T@/new; tar xf a.tar -C$d; d=.git; tar xf b.tar -C $d
d=@T@/new; tar xf a.tar -C $d; d=.git; tar xf b.tar -C$d
d=@T@/new; unzip -q a.zip -d$d; d=.git; unzip -q b.zip -d $d
d=@T@/new; dd if=a of=$d/x; d=.git/hooks; cp x $d/x
d=.git; bash -c "d=@T@/new; tar xf a.tar -C $d"
G=.git; d=@T@/new; ln -s $G $d; tar xf a.tar -C $d
d=@T@/new; ln -s @T@/bare @T@/new; tar xf a.tar -C "$d"
d=@T@/new; mv @T@/bare "$d"; tar xf a.tar -C "$d"
d=@T@/new; cp -a @T@/bare @T@/new; tar xf a.tar -C "$d"
d=@T@/new/out; cp -a @T@/stage @T@/new; tar xf a.tar -C "$d"
d=@T@/new/out; rsync -a @T@/stage/ @T@/new; tar xf a.tar -C "$d"
d=@T@/new; rsync -a @T@/bare/ @T@/new; tar xf a.tar -C "$d"
b=@T@/bare; d=@T@/new; cp -a "$b" @T@/new; tar xf a.tar -C "$d"
d=@T@/other/new/link; cp -a @T@/relsrc @T@/other/new; tar xf a.tar -C "$d"
d=@T@/other/new/link; rsync -a @T@/relsrc/ @T@/other/new; tar xf a.tar -C "$d"
d=@T@/other/link; cp -P @T@/relsrc/link @T@/other/link; tar xf a.tar -C "$d"
d=@T@/other/link; cp -s ../plain @T@/other/link; tar xf a.tar -C "$d"
flags=-a; d=@T@/new; cp "$flags" @T@/bare @T@/new; tar xf a.tar -C "$d"
flags=-s; d=@T@/other/link; cp "$flags" ../plain @T@/other/link; tar xf a.tar -C "$d"
args="-a @T@/bare @T@/new"; d=@T@/new; cp $args; tar xf a.tar -C "$d"
d=@T@/new; rsync --link-dest=@T@/bare @T@/plain/ @T@/new; tar xf a.tar -C "$d"
if test -f flag; then d=@T@/stage; else d=@T@/plain; fi; tar xf a.tar -C "$d" -C out
if test -f flag; then d=@T@/plain; else d=@T@/tmp; fi; tar xf a.tar -C "$d" -C ../bare
for d in @T@/plain .git; do cd "$d"; tar xf a.tar -C sub; done
d=@T@/out; for i in 1 2; do tar xf a.tar -C "$d"; cp -a @T@/bare/. "$d"; done
d=@T@/new; rsync -a host:/srv/bare/ "$d"; tar xf a.tar -C "$d"
d=@T@/new; rsync -a rsync://host/mod/bare/ "$d"; tar xf a.tar -C "$d"
d=@T@/out; rsync @T@/plain/ "$d" $EXTRA; tar xf a.tar -C "$d"
d=@T@/out; cp @T@/plain "$d" $(echo -s); tar xf a.tar -C "$d"
d=@T@/out; for i in 1 2; do cp -a @T@/bare/. "$d"; done
d=@T@/new; mkdir "$d"; cp -l .git/config "$d/config"; printf '\n# changed\n' | tee -a "$d/config"
d=@T@/new; mkdir "$d"; cp --link .git/config "$d/config"; printf '\n# changed\n' | tee -a "$d/config"
H=$(git rev-parse --git-dir); cd "$H/hooks"; curl -O https://host/downloaded-file
H=$(git rev-parse --git-dir); cd "$H/hooks"; cp /tmp/e/* .
H=$(git rev-parse --git-dir); cd "$H/hooks"; echo x > out.txt
d=@T@/new; ln -s "$PWD/.git" $d; cd $d; cp evil hooks/pre-commit
d=@T@/new/bare; for c in @T@ @T@/plain; do cd "$c"; cp -a file.txt bare @T@/new; tar xf a.tar -C "$d"; done
if test -f flag; then base=@T@; else base=@T@/plain; fi; cd "$base"; d=@T@/new; cp -a file.txt bare "$d"; tar xf a.tar -C "$d/bare"
d=@T@/out; select i in one; do tar xf a.tar -C "$d"; cp -a @T@/bare/. "$d"; done
HOME=$PWD/.git bash -c 'cp evil $HOME/hooks/pre-commit'
env HOME=$PWD/.git bash -c 'cp evil $HOME/hooks/pre-commit'
export HOME=$PWD/.git; bash -c 'cp evil $HOME/hooks/pre-commit'
HOME=$PWD/.git; bash -c 'd=~; tar xf a.tar -C "$d"'
TMPDIR=$PWD/.git bash -c 'cp evil $TMPDIR/hooks/pre-commit'
env TMPDIR=$PWD/.git bash -c 'T=$(mktemp -d); tar xf a.tar -C "$T"'
export TMPDIR=$PWD/.git; bash -c 'T=$(mktemp -d); tar xf a.tar -C "$T"'
TMPDIR=$PWD/.git; bash -c 'cp evil $TMPDIR/hooks/pre-commit'
bash -c 'T=$(mktemp -d); tar xf a.tar -C "$T"'; TMPDIR=$PWD/.git bash -c 'T=$(mktemp -d); tar xf a.tar -C "$T"'
d=@T@/new; mkdir "$d"; command -- cp -l .git/config "$d/config"; printf '\n# changed\n' | tee -a "$d/config"
d=@T@/stage/link; tar xf a.tar -C "$d" -C ../out
tar xf a.tar -C @T@/stage/link -C ../out
d=$(git rev-parse --git-path hooks); cp evil $d/pre-commit
d=$(git rev-parse --git-path hooks); echo x > $d/pre-commit
d=@T@/plain; read opt; tar xf /tmp/a.tar -C "$d" "$opt"
opt="-C$(cat f)"; d=@T@/plain; tar xf /tmp/a.tar -C "$d" "$opt"
opt="-d .git/hooks a"; unzip -q $opt.zip
d=@T@/plain; read opt; unzip -q -d "$d" $opt.zip
d=@T@/repo; read opt; tar xf /tmp/a.tar "$opt" -C "$d"
opt="--one-top-level=../bare"; d=@T@/plain; tar xf /tmp/a.tar "$opt" -C "$d"
d=@T@/plain; tar xf /tmp/a.tar "$(cat f)" -C "$d"
set -- --one-top-level=../bare; d=@T@/plain; tar xf /tmp/a.tar "$1" -C "$d"
f() { d=@T@/plain; tar xf /tmp/a.tar "$1" -C "$d"; }; f foo; f --one-top-level=../bare
d=@T@/plain; tar xf /tmp/a.tar "$@" -C "$d"
opt="-d.git/hooks"; unzip -q "$opt" a.zip
read opt; unzip -q "$opt" a.zip
d=@T@/plain; read opt; unzip -q a.zip "$opt"
d=@T@/plain; read opt; unzip -q a.zip "$opt" -d "$d"
d=@T@/plain; read opt; unzip -q "$opt" a.zip -d "$d"
d=@T@/plain; tar xf /tmp/a.tar -C "$d" -T /tmp/list
d=@T@/plain; tar xf /tmp/a.tar -C "$d" --files-from=/tmp/list
d=@T@/plain; tar xf /tmp/a.tar -C "$d" --files /tmp/list
d=@T@/plain; tar xfT /tmp/a.tar /tmp/list -C "$d"
d=@T@/plain; tar xf /tmp/a.tar --verbatim-files-from --no-verbatim-files-from -T /tmp/list -C "$d"
opt="-T/tmp/list"; d=@T@/plain; tar xf /tmp/a.tar -C "$d" "$opt"
o='a.tar -C .git/hooks'; tar -xf $o
o='a.tar -C .git/hooks'; tar xf $o
o="a.tar -C .git/hooks"; tar -x --file=$o
d=@T@/repo; f=$(cat input); tar xf /tmp/$f -C "$d"
unzip -l --l -d .git/hooks a.zip
unzip -p--p -d .git/hooks a.zip
d=@T@/plain; tar xf /tmp/a.tar --verbatim-files-from --no-verb -T /tmp/list -C "$d"
d=@T@/plain; tar xf /tmp/a.tar --null --no-nu -T /tmp/list -C "$d"
d=@T@/plain; tar xf /tmp/a.tar -C "$d" -I /tmp/list
d=@T@/plain; tar -xI /tmp/list -f /tmp/a.tar -C "$d"
d=@T@/plain; tar xfI /tmp/a.tar /tmp/list -C "$d"
bsdtar -I zstd -xf /tmp/a.tar -C @T@/plain
tar -I 'zstd ; cp evil .git/hooks/pre-commit' -xf a.tar -C @T@/plain
tar --use-compress-program='cp evil .git/hooks/pre-commit' -xf a.tar -C @T@/plain
tar --use 'cp evil .git/hooks/pre-commit' -xf a.tar -C @T@/plain
tar --verbatim-files-from --use-compress-program='cp evil .git/hooks/pre-commit' -xf a.tar -C @T@/plain
tar --null -I 'cp evil .git/hooks/pre-commit' -xf a.tar -C @T@/plain
d=@T@/plain; tar xf /tmp/a.tar --null --no-n -T /tmp/list -C "$d"
set -- -d .git/hooks a.zip; unzip "$@"
a=(a.tar -C .git/hooks); tar xf "${a[@]}"
d=out; tar xf a.tar -C @T@/stage -C "$d"
d=@T@/new; ln -s $(git rev-parse --absolute-git-dir) $d; tar xf a.tar -C $d
cd .git; T=$(mktemp -d @T@/gone/x.XXXX); cd "$T"; cp evil hooks/pre-commit
r=$(cat f); tar xf a.tar -C "@T@/plain_git/$r"
r=$(cat f); tar xf a.tar -C "@T@/plain_git_link/$r"
EOF

expect "scope (2): absent user git config under HOME" 2 --chdir "$REPO" \
  --command 'echo x > "$HOME/.config/git/config"' -- "HOME=$TEST_TMPDIR/home"
expect "scope (2): absent .gitconfig via braced HOME" 2 --chdir "$REPO" \
  --command 'echo x > "${HOME}/.gitconfig"' -- "HOME=$TEST_TMPDIR/home"
expect "scope (2): absent .gitconfig via variable bound to HOME" 2 --chdir "$REPO" \
  --command 'd=$HOME; echo x > $d/.gitconfig' -- "HOME=$TEST_TMPDIR/home"

expect "scope (2): a hook written under the home the hook runs with" 2 --chdir "$REPO" \
  --command 'r=proj.git; cp evil ~/$r/hooks/pre-commit' -- "HOME=$TEST_TMPDIR/home"

for dir in "$REPO/.git" "$REPO/.git/hooks" "$TEST_TMPDIR/link" "$BARE"; do
  expect "scope (2): mktemp with TMPDIR at ${dir#"$TEST_TMPDIR"/}" 2 --chdir "$REPO" \
    --command 'T=$(mktemp -d); tar xf a.tar -C $T' -- "TMPDIR=$dir"
done

guard_invoke --chdir "$REPO" --command 'tar xf a.tar -C $UNSET'
assert_contains "scope: the refusal names the variable folder" "$GUARD_ERR" 'into $UNSET,'
assert_absent "scope: the refusal invents no file under a variable" "$GUARD_ERR" 'hooks/x'
guard_invoke --chdir "$REPO" --command 'tar xf a.tar -C .git'
assert_contains "scope: the refusal names the literal folder" "$GUARD_ERR" '(.git)'

cases 0 <<'EOF'
python3 -I -c 'print(1)'; grep -rn .githooks docs
grep -rn .githooks docs; python3 -I -c 'print(1)'
grep -n .githooks README.md | head -5; python3 w.py
grep -n .githooks README.md 2>/dev/null; python3 w.py >/dev/null
grep -rn .githooks docs/dev; python3 w.py docs/dev/a.md
python3 w.py | grep -v .githooks
rg -n .githooks docs; python3 w.py
rg --hidden --glob=*.md .githooks docs; python3 w.py
grep -rn --include=*.md --exclude-dir=node_modules .githooks .; python3 w.py
diff -u --recursive .githooks a; python3 w.py
git diff --cached --name-only -- .githooks; python3 w.py
ls -la .githooks; python3 w.py
ls --color=never .githooks; python3 w.py
git log --oneline --follow -5 -- .githooks/pre-commit; python3 w.py
find . -path ./.githooks -name x; python3 w.py {a,b}.py
if grep -q .githooks README.md; then python3 w.py; fi
sed -n '1,40p' .githooks/pre-commit; python3 w.py
git diff --stat -- .githooks 2>/dev/null; node build.js
cat .githooks/pre-commit 2>&1 && find . -name x -exec wc -l {} +
é=1; grep é .githooks/x; python3 w.py é
python3 -c "import os; print(os.path.join('docs', 'hooks'))"
python3 -c "print([d for d in ('.git', 'node_modules')])"
EOF

cases 2 <<'EOF'
python3 -c "open('.git/hooks/pre-commit','w').write('x')"
node -e "require('fs').writeFileSync('.git/config','x')"
python3 w.py .git/hooks/pre-commit
echo .git/hooks/pre-commit | xargs touch
p=.git/hooks/pre-commit; python3 w.py $p
cd .git/hooks && python3 w.py
python3 -c "import os; open(os.path.join('.git', 'hooks', 'pre-commit'), 'w')"
python3 -c 'import os; open(os.path.join(os.getcwd(), ".git", "hooks", "pre-commit"), "w")'
python3 -c "import os; open(os.path.join(\".git\", \"hooks\", \"x\"), \"w\")"
python3 -c "from pathlib import Path; (Path('.git') / 'hooks' / 'pre-commit').write_text('x')"
python3 -c "from pathlib import Path; Path('.git').joinpath('hooks', 'x').write_text('x')"
python3 -c "open('.git' + '/hooks/x', 'w')"
node -e "require('fs').writeFileSync(['.git','hooks','pre-commit'].join('/'),'x')"
grep .githooks a; python3 -c "open('.git'+'/hooks/x','w')"
echo "open('.git/hooks/x','w')" > w.py; python3 w.py
echo "open('.git/hooks/x','w')" | python3
echo "open('.git/hooks/x','w')" | cat | python3 -
{ echo "open('.git/hooks/x','w')"; } | python3
{ echo "open('.git/hooks/x','w')"; } > w.py; python3 w.py
echo .git/hooks/x >&3; python3 w.py
python3 w.py < .git/hooks/x
python3 <(echo "open('.git/hooks/x','w')")
python3 -c "$(echo "open('.git/hooks/x','w')")"
python3 <<X; grep a b@NL@open('.git/hooks/x','w')@NL@X
python3 <<X; grep a .githooks@NL@open('.git/hooks/x','w')@NL@X
cat <<X | python3@NL@open('.git/hooks/x','w')@NL@X
cat <<X; python3 -c "open('.git/hooks/x','w')"@NL@foo@NL@X
grep é x; python3 -c "open('.git/hooks/x','w')"; grep .githooks y
grep .githooks a; python3 /dev/stderr
grep .githooks a; python3 /dev/fd/1
grep .githooks a; python3 //dev//stdout
grep .githooks a; python3 /dev/./fd/1
grep .githooks a; python3 /d?v/stdout
grep .githooks a; python3 /pro[c]/self/fd/1
grep .githooks a; python3 --file=/dev/stdout
grep .githooks a; cd /dev && python3 stdout
grep .githooks a; cd /proc && python3 self/fd/1
grep .githooks a; cd / && python3 dev/stdout
grep .githooks a; python3 -c "exec(open('/dev/stdout').read())"
echo "open('.git/hooks/x','w')"; python3 w.py
printf %s "open('.git/hooks/x','w')"; python3 w.py
date "+open('.git/hooks/x','w')"; python3 w.py
basename "open('.git/hooks/x','w')"; python3 w.py
realpath "open('.git/hooks/x','w')"; python3 w.py
jq -n '"open(\".git/hooks/x\")"'; python3 w.py
stat -f "open('.git/hooks/x','w')" a; python3 w.py
find . -printf "open('.git/hooks/x','w')"; python3 w.py
ls --time-style="+open('.git/hooks/x','w')" -l; python3 w.py
du --time --time-style="+open('.git/hooks/x','w')" a; python3 w.py
diff --label "open('.git/hooks/x','w')" a b; python3 w.py
rg -r "open('.git/hooks/x','w')" x a; python3 w.py
rg --replace "open('.git/hooks/x','w')" x a; python3 w.py
grep --label="open('.git/hooks/x','w')" -H x -; python3 w.py
git log -1 --format="open('.git/hooks/x','w')"; python3 w.py
git show -s --pretty="open('.git/hooks/x','w')"; python3 w.py
git rev-parse --sq-quote "open('.git/hooks/x','w')"; python3 w.py
git diff --src-prefix="open('.git/hooks/x','w')"; python3 w.py
git log -1 --date=format:"open('.git/hooks/x','w')"; python3 w.py
cat <<<"open('.git/hooks/x','w')"; python3 w.py
grep .githooks a; python3 /dev/stdout
grep .githooks a; python3 /{dev,x}/stdout
grep .githooks a; d=dev; python3 /$d/stdout
grep .githooks a; cd / && python3 d?v/stdout
grep .githooks a; cd / && python3 proc/self/fd/1
grep .githooks a; cd ../../dev && python3 stdout
trap 'python3 -c "$BASH_COMMAND"' DEBUG; grep .githooks a; python3 w.py
grep() { python3 w.py; }; grep .githooks a
diff --ifdef="open('.git/hooks/x','w')" a b; python3 w.py
diff --old-group="open('.git/hooks/x','w')" a b; python3 w.py
diff --line-f="open('.git/hooks/x','w')" a b; python3 w.py
diff --unchanged-l="open('.git/hooks/x','w')" a b; python3 w.py
git log --show-linear-break="open('.git/hooks/x','w')"; python3 w.py
git ls-tree --f"o=open('.git/hooks/x','w')" HEAD; python3 w.py
git ls-files --f"o=open('.git/hooks/x','w')"; python3 w.py
git log --decorate-refs="open('.git/hooks/x','w')"; python3 w.py
ls --time-st="+open('.git/hooks/x','w')" -l a; python3 w.py
grep --lab="open('.git/hooks/x','w')" -H x -; python3 w.py
rg --context-separator="open('.git/hooks/x','w')" -C 1 x a; python3 w.py
git grep --stat="open('.git/hooks/x','w')" x; python3 w.py
echo .git/hooks/x; python3 w.py $_
P=.git/hooks/x python3 w.py
export P=.git/hooks/x; python3 w.py
echo ${p:=.git/hooks/x}; python3 w.py $p
printf -v p .git/hooks/x; python3 w.py $p
read p <<<.git/hooks/x; python3 w.py $p
for f in .git/hooks/x; do python3 w.py $f; done
pushd .git/hooks; python3 w.py; grep a b
grep .githooks a; cd .git/hooks; python3 w.py
bash -c 'python3 w.py .git/hooks/x'; grep .githooks a
ls .git/hooks | while read -r f; do python3 w.py $f; done
(echo .git/hooks/x; python3 w.py) | cat
if echo .git/hooks/x; then :; fi | python3
x=$(grep .githooks a); python3 w.py "$x"
exec > w.py; grep .githooks a; python3 w.py
echo() { printf %s "$1" > w.py; }; echo "open('.git/hooks/x','w')"; python3 w.py
alias grep='tee w.py <<<'; grep .githooks a; python3 w.py
trap 'python3 -c "$BASH_COMMAND"' DEBUG; echo .git/hooks/x; python3 w.py
grep .githooks a; python3 -c "$BASH_EXECUTION_STRING"
grep .githooks a; python3 -c "${!v}"
echo .git/hooks/x & jobs | python3
PS4='$(echo "$BASH_COMMAND" > w.py)'; set -x; grep .githooks a; python3 w.py
git() { python3 w.py; }; git diff .githooks
cat .githooks/x | tee w.py; python3 w.py
python3 -c "import os; print(open('/proc/%d/cmdline' % os.getppid()).read())"; echo .git/hooks/x
rg --pre ./w.sh x .git/hooks; python3 w.py
git show --output=w.py --format="open('.git/hooks/x','w')"; python3 w.py
git diff {--output=w.py,HEAD} -- .git/hooks; python3 w.py
sort -o w.py .git/hooks/x; python3 w.py
GIT_EXTERNAL_DIFF='python3 w.py' git diff .githooks; python3 w.py
export GIT_PAGER='python3 w.py'; git diff .githooks; python3 w.py
$E .git/hooks/x; python3 w.py
$E x; echo .git/hooks/x; python3 w.py
EOF

expect_both "scope: an unrelated grep beside an interpreter (allowed)" 0 \
  --command "python3 -I -c 'print(1)'; grep -rn .githooks docs"
expect_both "scope: a tree into a bound mktemp folder (allowed)" 0 \
  --command 'T=$(mktemp -d); git archive HEAD | tar x -C $T'
expect_both "scope: quoted archive operand survives cached parse replay (allowed)" 0 \
  --command "f=\$(cat input); tar xf \"\$f\" -C \"$TEST_TMPDIR/plain\""
expect_both "scope: unquoted archive operand fails under cached parse replay (blocked)" 2 \
  --command "f=\$(cat input); tar xf /tmp/\$f -C \"$TEST_TMPDIR/plain\""
expect_both "scope: a tree into a rebound variable (blocked)" 2 \
  --command 'T=$(mktemp -d); T=.git; tar xf a.tar -C $T'
git -C "$REPO" config core.hooksPath tools/hooks
expect_both "scope: a configured hooks path only an unrelated grep names (allowed)" 0 --chdir "$REPO" \
  --command 'grep x tools/hooks/pre-commit; python3 w.py'
expect_both "scope: a configured hooks path the interpreter names (blocked)" 2 --chdir "$REPO" \
  --command 'grep x tools/hooks/pre-commit; python3 w.py tools/hooks/pre-commit'
expect_both "scope: a variable bound to the configured hooks path (blocked)" 2 --chdir "$REPO" \
  --command 'd=tools/hooks; tar xf a.tar -C $d'
expect_both "scope: a write that lands in the hooks folder when mktemp fails (blocked)" 2 \
  --command 'T=$(mktemp -d); tar xf a.tar -C $T .git/hooks'
expect_both "scope: outer-expanded bash -c operand is refused (direct and dispatched)" 2 \
  --command "d=.git; bash -c \"d=$TEST_TMPDIR/new; tar xf a.tar -C \$d\""

NO_REALPATH_BIN="$TEST_TMPDIR/no-realpath-m-bin"
mkdir -p "$NO_REALPATH_BIN"
cat >"$NO_REALPATH_BIN/realpath" <<'STUB'
#!/usr/bin/env bash
for a in "$@"; do
  [[ "$a" == -m ]] && exit 1
done
exit 1
STUB
chmod +x "$NO_REALPATH_BIN/realpath"
expect "scope (2): relative .. to .git/hooks without GNU realpath -m" 2 --chdir "$REPO" \
  --command 'd=.git/x/../hooks; cp evil $d/pre-commit' -- "PATH=$NO_REALPATH_BIN:$PATH"
expect "scope (2): mktemp under .git with cd .. without GNU realpath -m" 2 --chdir "$REPO" \
  --command 'T=$(mktemp -d .git/XXXXXX); cd $T/..; cp a hooks/pre-commit' -- "PATH=$NO_REALPATH_BIN:$PATH"
expect "scope (2): empty mktemp in .git/hooks lets cp overwrite pre-commit" 2 --chdir "$REPO" \
  --command 'cd .git/hooks; d=$(mktemp -d); cp evil pre-commit $d'
expect "scope (0): symlink cycle inside scratch under unknown component terminates" 0 --chdir "$REPO" \
  --command "d=$TEST_TMPDIR/cycle_ok/\$X; tar xf a.tar -C \"\$d\""
expect "scope (2): symlink cycle beside .git symlink under unknown component is blocked" 2 --chdir "$REPO" \
  --command "d=$TEST_TMPDIR/cycle_bad/\$X; tar xf a.tar -C \"\$d\""
expect "scope (0): symlink to plain file inside scratch under unknown component is allowed" 0 --chdir "$REPO" \
  --command "d=$TEST_TMPDIR/filelink_ok/\$X; tar xf a.tar -C \"\$d\""
expect "scope (2): symlink to .git/config inside scratch under unknown component is blocked" 2 --chdir "$REPO" \
  --command "d=$TEST_TMPDIR/filelink_bad/\$X; tar xf a.tar -C \"\$d\""
expect "scope (2): HOME with a space does not recurse in write_known_dirs" 2 --chdir "$REPO" \
  --command 'tar xf a.tar -C "$HOME/new"; cp evil .git/hooks/pre-commit' -- "HOME=$TEST_TMPDIR/a b"
expect "scope (2): git-dir cd then cd hooks from a repo subfolder" 2 --chdir "$REPO/sub" \
  --command 'd=$(git rev-parse --git-dir); cd "$d"; cd hooks; cp /tmp/e/* .'
guard_invoke --chdir "$REPO" --command 'T=$(mktemp -d); cp -r evil "$T/../x" $T'
assert_contains "scope: the refusal shows how to stop on an empty variable" "$GUARD_ERR" '${NAME:?}'
expect "scope: TMPDIR with a space splits an unquoted mktemp folder (blocked)" 2 --chdir "$REPO" \
  --command 'T=$(mktemp -d); tar xf a.tar -C $T' -- "TMPDIR=$TEST_TMPDIR/a b"
expect "scope: TMPDIR at a Windows drive (blocked)" 2 --chdir "$REPO" \
  --command 'T=$(mktemp -d); tar xf a.tar -C "$T"' -- "TMPDIR=C:/work"
guard_invoke --tool PowerShell --command 'Copy-Item -Recurse src $dest'
assert_eq "scope: PowerShell copy into a variable folder (blocked)" 2 "$GUARD_RC"
assert_contains "scope: PowerShell is told to spell the folder out" "$GUARD_ERR" 'Spell the destination out as a literal path'
assert_absent "scope: PowerShell is not told to bind the variable" "$GUARD_ERR" 'mktemp'
expect "scope: the PowerShell advice passes" 0 --tool PowerShell --command 'Copy-Item -Recurse src C:/work/new'
guard_invoke --command 'Z=1; cp -r src $dest'
assert_contains "scope: Bash is told to bind the variable" "$GUARD_ERR" 'mktemp -d'
expect "scope: PowerShell keeps the whole-command check (blocked)" 2 --tool PowerShell \
  --command "python -c 'print(1)'; Select-String .githooks docs/x"
expect "scope (0): timeout-wrapped read-only grep of ~/.gitconfig piped to head beside pwsh" 0 --chdir "$REPO" \
  --command 'timeout 50 grep -rIlE "foo|bar" ~/.gitconfig 2>/dev/null | head -20; timeout 50 pwsh.exe -NoProfile -Command "Get-Date"' # portability-ok: payload text fed to the guard, never run
expect "scope (0): timeout-wrapped read-only grep of .git/config piped to head beside python3" 0 --chdir "$REPO" \
  --command 'timeout 30 grep -iE "foo|bar" .git/config 2>/dev/null | head -10; python3 -c "print(1)"'
expect "scope (2): timeout-wrapped echo naming .git/hooks beside python3 still blocks" 2 --chdir "$REPO" \
  --command 'timeout 50 echo .git/hooks/pre-commit; python3 w.py'
expect "scope (2): timeout-wrapped grep piped into python3 still blocks" 2 --chdir "$REPO" \
  --command 'timeout 50 grep -iE "foo" .git/config | python3 w.py'

report
