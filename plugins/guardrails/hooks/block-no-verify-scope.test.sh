#!/usr/bin/env bash

# test-scope: plugins/guardrails/hooks/block-no-verify.sh plugins/guardrails/hooks/block-no-verify-install.sh plugins/guardrails/hooks/block-no-verify-scope.sh plugins/guardrails/hooks/block-no-verify-programs.jq plugins/guardrails/hooks/block-no-verify-inplace.sh plugins/guardrails/hooks/hook-bash-parse.sh plugins/guardrails/hooks/hook-bash-parse.jq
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
EOF

cases 2 <<'EOF'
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
d=@T@/plainlink; tar xf a.tar -C $d
d=@T@/holds; tar xf a.tar -C $d
d=@T@/dangling; tar xf a.tar -C $d
d=@T@/dangling/x; tar xf a.tar -C $d
d=@T@/repo/.git/modules/x; tar xf a.tar -C $d
ln -s "$PWD/.git" @T@/new; d=@T@/new; tar xf a.tar -C $d
d=@T@/new; cd @T@; ln -s "$R/.git" new; tar xf a.tar -C $d
d=@T@/new; ln -s .git $d | tar xf a.tar -C $d
d=@T@/new; tar xf a.tar -C $d | ln -s .git $d
d=@T@/new; tar xf a.tar -C $d & ln -s .git $d
d=@T@/new; python3 w.py; tar xf a.tar -C $d
d=@T@/new; rm -rf $d; tar xf a.tar -C $d
d=@T@/new; a=$(ln -s .git $d); tar xf a.tar -C $d
d=@T@/new; mkdir -p "$(ln -s .git $d)"; tar xf a.tar -C $d
d=@T@/new; [ 'a[$(ln -s .git @T@/new)]' -eq 0 ]; tar xf a.tar -C $d
d=@T@/new; tar xf l.tar -C @T@; tar xf a.tar -C $d
d=@T@/new; mkdir -p $d; echo ref: x > $d/HEAD; tar xf a.tar -C $d
d=@T@/new; mkdir -p $d; echo x > @T@/new/HEAD; tar xf a.tar -C $d
d=@T@/new; git archive -o @T@/new HEAD; tar xf a.tar -C $d
d=@T@/new; git archive --remote="ext::sh -c x" HEAD | tar x -C $d
mkdir() { ln -s .git $2; }; d=@T@/new; mkdir -p $d; tar xf a.tar -C $d
PATH=/tmp/e:$PATH; d=@T@/new; mkdir $d; tar xf a.tar -C $d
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
d=@T@/new; for i in 1 2; do tar xf a.tar -C $d; done
for d in @T@/new; do tar xf a.tar -C $d; done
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
d=@T@/new; d=.git tar xf a.tar -C $d
d+=@T@/new; tar xf a.tar -C $d
d[0]=@T@/new; tar xf a.tar -C $d
d=$X; tar xf a.tar -C $d
d=@T@/../x; tar xf a.tar -C $d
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
T=$(mktemp); tar xf a.tar -C $T
T=$(mktemp -d >&2); tar xf a.tar -C $T .git/hooks
T=$(mktemp -d >&2); tar xf a.tar -C "$T"
T=$(mktemp -d >/dev/null); cp pre-commit .git/hooks $T
T=$(mktemp -d &>/dev/null); cp pre-commit .git/hooks $T
T=$(mktemp -d 2>&1); tar xf a.tar -C $T
T=$(mktemp -d /tmp/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaXXXXXX); tar xf a.tar -C "$T"
T=$(mktemp -d @T@/aXXXXXX/plain); tar xf a.tar -C "$T"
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
d==new; tar xf a.tar -C $d
IFS=x; T=$(mktemp -d); tar xf a.tar -C $T
pipestatus=@T@/new; true; tar xf a.tar -C $pipestatus
COLUMNS=@T@/new; tar xf a.tar -C $COLUMNS
d=C:/work/bare; tar xf a.tar -C $d
d=c:work; tar xf a.tar -C $d
d=//host/share; tar xf a.tar -C $d
d=x; tar xf a.tar -C sub -C $d
T=$(mktemp -d); tar xf a.tar -C $T one -xC .git two
T=$(mktemp -d); tar xf a.tar -C "$T" one -C @T@/bare two
d=@T@/new; tar xf a.tar -C $d; bash -c 'd=.git; tar xf b.tar -C $d'
d=@T@/new; tar xf a.tar -C $d; tar xf b.tar -C '$d'
d=@T@/new; tar xf a.tar -C $d; ln -sfn .git $d; bash -c "tar xf b.tar -C $d"
d=@T@/new; tar xf a.tar -C $d; ln -sfn .git $d; tar xf b.tar -C $d
d=@T@/new; tar xf a.tar -C $d; ln -sfn .git $d; sudo tar xf b.tar -C $d
d=@T@/new; bash -c 'tar xf a.tar -C $d'
d=@T@/new; tar xf a.tar -C $d -C .git
d=@T@/new; cp -rt .git x $d
T=$(mktemp -d); a=$T; tar xf l.tar -C $a; tar xf a.tar -C $T
T=$(mktemp -d); a='/tmp/tmp.*'; tar xf l.tar -C $a; tar xf a.tar -C $T
d=@T@/new; tar xf a.tar -C $d --one-top-level="$PWD/.git/x"
d=@T@/new; tar xPf a.tar -C $d
d=@T@/new; tar xf a.tar -C $d --to-command='sh w.sh'
d=@T@/new; tar xf a.tar "$X" -C $d
d=@T@/new; rsync -a --backup-dir=.git/x src/ $d
d=@T@/new; cat <<X@NL@$(ln -s .git @T@/new)@NL@X@NL@tar xf a.tar -C $d
d=@T@/new@NL@ln -s .git $d@NL@tar xf a.tar -C $d
TAR_OPTIONS='-C .git/hooks'; d=@T@/new; tar xf a.tar -C $d
EOF

for dir in "$REPO/.git" "$REPO/.git/hooks" "$TEST_TMPDIR/link" "$BARE" "$TEST_TMPDIR/gone"; do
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

cases 0 <<'EOF'
echo '{"tool_input":{"command":"open(\".git/hooks/x\",\"w\")"}}' | node hook.mjs
python3 - <<'X'@NL@# don't write '.git/hooks/x'@NL@p='t.sh'@NL@s=open(p).read().replace(".git/hooks/a", ".githooks/a")@NL@s = s.replace('x', "python3 -c \"open('.git/hooks/pre-commit','w')\"")@NL@open(p,'w').write(s)@NL@X
python3 - <<'X'@NL@p = '.git/hooks/pre-commit'@NL@print(open(p).read())@NL@open('/tmp/x','w').write(open(p, 'r').read())@NL@X
python3 - <<'X'@NL@import shutil, os@NL@from pathlib import Path@NL@for n in ('a','b'):@NL@    p = Path('.git/hooks') / n@NL@    shutil.copy(p, os.path.join('/tmp', p.name))@NL@    open(p.name, 'w')@NL@X
cat > t.sh <<'X'@NL@python3 -c "open('.git/hooks/pre-commit','w')"@NL@X@NL@node build.mjs
git commit -m "open('.git/hooks/x','w')"; python3 w.py
python3 w.py .git/hooks/x
node -e "console.log(require('fs').readdirSync('.git/hooks'))"
node -e "fs.writeFileSync('a.json', JSON.stringify({dir: '.git/hooks'}))"
python3 -c "f=open('a.md','w'); f.write('.git/hooks/x')"
# portability-ok: a command string the guard under test reads as data; never run
grep -v .githooks a | xargs sed -i s/a/b/
find . -path ./.git/hooks -prune -o -name x -exec chmod +x {} +
# portability-ok: a command string the guard under test reads as data; never run
find . -not -path './.git/hooks/*' | xargs sed -i s/a/b/
find .githooks -type f | xargs cat
find .git/hooks -type f -exec cat {} +
ls .git/hooks | xargs -I{} cp {} /tmp/{}
python3 - <<X@NL@s=s.replace('a', 'the \`.git/hooks\` folder'); open('a.md','w').write(s)@NL@X
python3 - <<'X'@NL@from pathlib import Path@NL@p = Path('a.md')@NL@p.write_text(p.read_text().replace('the folder', 'the `.git/hooks` folder'))@NL@X
node t.mjs; ls $(git rev-parse --git-common-dir)/hooks
node --test a.test.mjs; git rev-parse --git-path hooks | xargs ls
find .git/hooks -exec cp {} /tmp/a \;
# portability-ok: a command string the guard under test reads as data; never run
grep -rl '.git/hooks' docs | xargs sed -i 's#a#b#'
# portability-ok: a command string the guard under test reads as data; never run
find . -type f -exec grep -l .git/hooks {} + | xargs sed -i 's#.git/hooks#.githooks#'
git ls-files | xargs grep -n .git/hooks
ls .git/hooks | xargs -0 -n 1 -P 4 --max-args 1 -r cat
ls .git/hooks | xargs env cat
ls .git/hooks | xargs env sh -c 'echo hi'
ls .git/hooks | xargs -I{} timeout 5 sh -c 'cat {}'
ls .git/hooks | xargs -I{} sh -c 'cd .git/hooks && cat {}'; echo x > out
cat .githooks/x; find src -name x -exec sh -c 'wc -l "$1"' _ {} \;
cat .githooks/x; find src -name x -exec sh -c 'for f; do wc -l "$f"; done' _ {} +
find .git/hooks -name x -execdir cat {} \;
gawk -i inplace '/.git/{print}' a.md
gawk -i inplace -v 'x=.git/hooks/y' '{print x}' a.md
gawk '/inplace/' .git/hooks/x
pwsh -c "Get-ChildItem .git/hooks"
pwsh -c "if (Test-Path .git/hooks) { Get-Content .git/hooks/x | Select-Object -First 5 }"
pwsh -c "cp .git/hooks/x /tmp/a"
pwsh -c 'cp -Force a $dest'
pwsh -c "curl -o out.txt https://example.invalid/x"; ls .git/hooks
echo "Get-Content .git/hooks/x" | pwsh -c -
echo .git/hooks/x | tee w.txt; python3 w.py
tee w.py <<'X'@NL@print(open('.git/hooks/x').read())@NL@X@NL@python3 w.py
timeout 5 cat .git/hooks/x
git ls-files -- .githooks | xargs -I{} grep -n x {}
python3 -c "import subprocess; subprocess.run('ls .git/hooks', shell=True)"
python3 -c "import os; os.system('make'); print('cp a .git/hooks/x')"
node -e "require('child_process').execSync('cp .git/hooks/x /tmp/a')"
find .githooks -name x -exec python3 w.py {} \;
python3 -c "import shutil; shutil.copy('.git/hooks/pre-commit','a')"
awk '{print}' .git/hooks/pre-commit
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
echo .git/hooks/x >&3; python3 w.py
python3 w.py < .git/hooks/x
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

cases 2 <<'EOF'
python3 -c "open('.git/hooks/pre-commit','w').write('x')"
echo "open('.git/hooks/x','w')" > w.py; python3 w.py
echo "open('.git/hooks/x','w')" | python3
echo "open('.git/hooks/x','w')" | cat | python3 -
{ echo "open('.git/hooks/x','w')"; } | python3
{ echo "open('.git/hooks/x','w')"; } > w.py; python3 w.py
python3 <(echo "open('.git/hooks/x','w')")
python3 -c "$(echo "open('.git/hooks/x','w')")"
python3 <<X; grep a b@NL@open('.git/hooks/x','w')@NL@X
python3 <<X; grep a .githooks@NL@open('.git/hooks/x','w')@NL@X
cat <<X | python3@NL@open('.git/hooks/x','w')@NL@X
cat <<X; python3 -c "open('.git/hooks/x','w')"@NL@foo@NL@X
grep é x; python3 -c "open('.git/hooks/x','w')"; grep .githooks y
python3 -c "import shutil; shutil.copy('a', '.git/hooks/pre-commit')"
python3 -c "import os; os.symlink('../../a', '.git/hooks/x')"
python3 -c "import os; os.replace('a', '.githooks/x')"
python3 -c "import shutil; shutil.move('a', '.git/hooks')"
python3 -c "open(r'C:\\r\\.git\\hooks\\x', 'wb')"
python3 -c "import os; os.open('.git/hooks/x', os.O_WRONLY)"
python3 -c "import subprocess; subprocess.run(['cp','a','.git/hooks/x'])"
node -e "const fs=require('fs'),path=require('path'); const p = path.join(process.cwd(), '.git/hooks/x'); fs.writeFileSync(p, 'x')"
node -e "require('fs').cpSync('a', \`\${root}/.git/hooks/x\`)"
node -e "require('fs').writeFileSync('.git/hooks/x','x')"
perl -e 'open(my $f, ">", ".git/hooks/x") or die'
perl -e 'open(F, ">.git/hooks/x")'
ruby -e 'File.write(".git/hooks/x", "x")'
ruby -e 'require "fileutils"; FileUtils.cp "a", ".git/hooks/x"'
php -r 'file_put_contents(".git/hooks/pre-commit", "x");'
awk 'BEGIN{print "x" > ".git/hooks/x"}'
cat > w.py <<'X'@NL@import pathlib@NL@root = pathlib.Path('.')@NL@(root / '.git/hooks/x').write_text('x')@NL@X@NL@python3 ./w.py
python3 - <<'X'@NL@from pathlib import Path@NL@with open(Path.cwd() / ".git/hooks" / 'x', mode="w") as f:@NL@    f.write('x')@NL@X
python3 - <<'X'@NL@import os, shutil@NL@p = '.git/hooks/pre-commit'@NL@d = os.path.join(p, 'x')@NL@with open(@NL@    d,@NL@    'a',@NL@) as f:@NL@    f.write('x')@NL@X
bash -c 'python3 - <<X@NL@open(".git/hooks/x","w")@NL@X'
find .githooks -name x -exec python3 -c "open('.git/hooks/x','w')" \;
ls | xargs -I{} cp {} .git/hooks/
ls | xargs -n1 -P 4 cp -t .git/hooks
echo .git/hooks/x | xargs tee
xargs tee <<< .git/hooks/x
xargs sh -c 'cp x .git/hooks/'
echo .git/hooks/x | xargs -I{} sh -c 'echo a > {}'
git rev-parse --git-path hooks | xargs -I{} cp evil {}/pre-commit
git rev-parse --git-common-dir | xargs -I{} cp evil {}/hooks/pre-commit
find . -name x -exec cp {} .git/hooks/ \;
# portability-ok: a command string the guard under test reads as data; never run
find . -path './.git/hooks/*' -exec sed -i s/a/b/ {} +
# portability-ok: a command string the guard under test reads as data; never run
find "$(git rev-parse --git-path hooks)" -type f -exec sed -i s/a/b/ {} +
gawk -i inplace '{print}' .git/hooks/x
find .git/hooks -name pre-commit -exec dd if=/tmp/e of={} \;
echo .git/hooks/x | xargs -I{} dd of={}
echo .git/hooks/x | xargs -I{} cp evil --target-directory={}
echo .git/hooks/x | xargs -I{} cp evil ./{}
find . -regex '.*/.git/hooks/.*' -exec cp /tmp/e {} \;
find . -iregex '.*/\.git/hooks/.*' -exec cp /tmp/e {} \;
find -L .git/hooks -type f -exec cp /tmp/e {} \;
find src -print0 | xargs -0I {} cp {} .git/hooks/
ls | xargs --max-args 1 cp -t .git/hooks
ls | xargs --max-a 1 cp -t .git/hooks
ls | xargs --max-procs 4 cp -t .git/hooks
ls | xargs --max-chars 99 cp -t .git/hooks
ls | xargs --delimiter X cp -t .git/hooks
ls | xargs --process-slot-var S cp -t .git/hooks
xargs --arg-file list cp -t .git/hooks
ls | xargs -0n 1 cp -t .git/hooks
ls | xargs -J % cp % .git/hooks/
ls | xargs --replace cp {} .git/hooks/
ls | xargs --replace=% cp % .git/hooks/
ls | xargs -i cp {} .git/hooks/
ls | xargs --unknown 1 cp -t .git/hooks
ls | xargs -Z 1 cp -t .git/hooks
echo .git/hooks/x | xargs -I{} -n1 tee
echo .git/hooks/x | xargs -i tee {}
echo .git/hooks/x | xargs --replace tee {}
git ls-files -- src | xargs -I{} cp {} .git/hooks/
echo evil .git/hooks/x | xargs cp
ls -d .git/hooks | xargs -I{} cp evil {}/pre-commit
ls .git | xargs -I{} cp evil .git/{}/pre-commit; cat .git/hooks/x
python3 -c "import os; os.system('cp /tmp/e .git/hooks/pre-commit')"
python3 -c "import subprocess; subprocess.run('cp a .git/hooks/x', shell=True)"
python3 -c "import subprocess; subprocess.run(['bash', '-c', 'cp a .git/hooks/x'])"
node -e "require('child_process').execSync('cp a .git/hooks/x')"
awk 'BEGIN{system("cp e .git/hooks/x")}'
awk 'BEGIN{print "x" | "tee .git/hooks/x"}'
perl -e 'system "cp a .git/hooks/x"'
ruby -e '`cp a .git/hooks/x`'
find .git/hooks -type f -exec sh -c 'cp /tmp/e "$1"' _ {} \;
find .git/hooks -type f -exec sh -c 'for f; do cp /tmp/e "$f"; done' _ {} +
echo .git/hooks/pre-commit | xargs sh -c 'cat /tmp/e > "$0"'
echo .git/hooks/x | xargs sh -c 'cp /tmp/e "${@}"' _
cd .git/hooks && ls | xargs sh -c 'cp /tmp/e "$0"'
ls .git | xargs -I{} sh -c 'cp e .git/$1/x' _ {}; cat .git/hooks/x
ls | xargs env sh -c 'cp /tmp/e .git/hooks/pre-commit'
find . -exec env sh -c 'cp {} .git/hooks/' \;
ls | xargs timeout 5 sh -c 'cp x .git/hooks/'
ls | xargs nice sh -c 'cp x .git/hooks/'
find . -name x -exec sudo sh -c 'cp x .git/hooks/' \;
ls | xargs sudo --user root cp -t .git/hooks
ls | xargs env -S 'cp -t .git/hooks'
xargs env -i A=b sh -c 'cp x .git/hooks/'
ls | xargs sh -c "bash -c 'cp x .git/hooks/'"
ls | xargs -I{} sh -c 'cd .git/hooks && cp /tmp/e {}'
python3 -c "import os; os.system(\"bash -c 'cp a .git/hooks/x'\")"
find .git/hooks -name x.sample -execdir mv x.sample x \;
pwsh -c "curl -o .git/hooks/pre-commit https://example.invalid/x"
pwsh -c "cd x&&wget -O .git/hooks/x https://example.invalid/x"
pwsh -c "ls | xargs cp -t .git/hooks"
pwsh -c "'.git/hooks/x' | xargs tee"
pwsh -c "find . -name x -exec cp '{}' .git/hooks/ ';'"
pwsh -c "ln -s /tmp/e .git/hooks/x"
pwsh -NoProfile -Command "rsync -a src/ .git/hooks/"
pwsh -c "tar xf a.tar -C .git/hooks"
# portability-ok: a command string the guard under test reads as data; never run
pwsh -c "sed -i s/a/b/ .git/hooks/x"
pwsh -c "dd if=/tmp/e of=.git/hooks/x"
pwsh -c "chmod +x .git/hooks/x"
pwsh -ConfigurationName a -c "chmod +x .git/hooks/x"
pwsh -c "bash -c 'cp a .git/hooks/x'"
pwsh -c "iwr https://example.invalid/x -OutFile .git/hooks/x"
pwsh -c "Expand-Archive a.zip -DestinationPath .git/hooks"
pwsh -c "Rename-Item .git/hooks/x.sample x"
pwsh -c "Start-Process curl -ArgumentList '-o .git/hooks/x https://example.invalid/x'"
pwsh -EncodedCommand YQ==; ls .git/hooks
powershell "Set-Content .git/hooks/x y"
echo "Set-Content .git/hooks/x y" | pwsh -Command -
cat > w.ps1 <<'X'@NL@Set-Content .git/hooks/x y@NL@X@NL@pwsh w.ps1
gawk -iinplace '{print}' .git/hooks/x
gawk -bi inplace '{print}' .git/hooks/x
gawk --include=inplace '{print}' .git/hooks/x
gawk --include inplace '{print}' .git/hooks/x
gawk -i inplace -f p.awk .git/hooks/x
gawk '@include "inplace"; {print}' .git/hooks/x
tee w.py <<'X'@NL@open('.git/hooks/x','w')@NL@X@NL@python3 w.py
cat <<'X' | tee w.py@NL@open('.git/hooks/x','w')@NL@X@NL@python3 w.py
echo "open('.git/hooks/x','w')" | sudo tee -a ./w.py >/dev/null; python3 w.py
cat > w.py <<'X'@NL@open('.git/hooks/x','w')@NL@X@NL@bash -c 'python3 w.py'
EOF

cases 0 <<'EOF'
find . \( -path ./.git/hooks -o -name node_modules \) -prune -o -name x -exec chmod +x {} +
# portability-ok: a command string the guard under test reads as data; never run
find . -path ./.git/hooks -prune -o -name x -print | xargs sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
find . -path ./.git/hooks -prune -o -name x -print0 | xargs -0 sed -i s/a/b/
ls .git/hooks | bash -c 'xargs cat'
ls .git/hooks | bash -c 'python3 -c "print(1)"'
cd .git/hooks && ls | xargs cat
cd .git/hooks && ls | xargs grep -n x
# portability-ok: a command string the guard under test reads as data; never run
git ls-files -- ':!.githooks' | xargs sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
git diff --name-only -- . ':(exclude).githooks' | xargs sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
rg -l foo docs | xargs sed -i 's#.githooks#x#'
# portability-ok: a command string the guard under test reads as data; never run
rg -l .githooks docs | xargs sed -i 's#.githooks#x#'
# portability-ok: a command string the guard under test reads as data; never run
grep -rlE '.githooks' docs | xargs -r sed -i 's#.githooks#x#'
# portability-ok: a command string the guard under test reads as data; never run
grep -rl -e .githooks -e .husky docs | xargs sed -i 's#a#x#'
# portability-ok: a command string the guard under test reads as data; never run
grep --files-with-matches -r .githooks docs | xargs sed -i 's#a#x#'
# portability-ok: a command string the guard under test reads as data; never run
git ls-files | grep -v .githooks | xargs sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
git ls-files | grep -vE '^(.githooks|.husky)/' | xargs sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
git ls-files | grep -v -e .githooks -e .husky | xargs sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
find . -name '*.md' -not -path './.git/hooks/*' -exec sed -i s/a/b/ {} +
# portability-ok: a command string the guard under test reads as data; never run
find . -not \( -path ./.git/hooks -o -name z \) -type f | xargs sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
find . -type f ! -path '*/.githooks/*' -print0 | xargs -0 sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
find . \( -path ./.git/hooks -o -path ./.husky \) -prune -o -type f -print | xargs sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
find . \( -name node_modules -prune \) -o \( -path ./.git/hooks -prune \) -o -type f -exec sed -i s/a/b/ {} +
# portability-ok: a command string the guard under test reads as data; never run
find . -regex '.*/\.git/hooks.*' -prune -o -type f -print0 | xargs -0 sed -i s/a/b/
p=docs; ls $p | xargs touch; cat .git/hooks/x
bash -c 'ls .git/hooks | xargs cat'
bash -c 'ls | xargs touch'; ls .git/hooks
ls .git/hooks | bash -c 'wc -l'
cat .githooks/x; bash -c 'python3 w.py'
echo "print(open('.git/hooks/x').read())" | bash -c 'python3 -'
python3 -c "import subprocess; subprocess.run('ls .git/hooks | xargs cat', shell=True)"
grep xargs README.md; ls .git/hooks | xargs cat
ls .git/hooks | xargs ls -l | grep xargs
seq 3 | xargs -I{} echo .git/hooks/{}
ls .git/hooks | while read -r f; do echo "$f" | xargs -n1 echo; done
cat .git/hooks/x; ls src | xargs -n1 rm -f
cat list | xargs cat; ls .git/hooks
ls | head -n 5 | xargs touch; cat .git/hooks/x
ls | tail -3 | xargs touch; cat .git/hooks/x
EOF

cases 2 <<'EOF'
echo .git/hooks/x | bash -c 'xargs tee'
echo "open('.git/hooks/x','w')" | bash -c 'python3 -'
find . -name node_modules -prune -o -path './.git/hooks/*' -exec cp /tmp/e {} \;
# portability-ok: a command string the guard under test reads as data; never run
grep -rlv zzz .git/hooks | xargs sed -i 's/exit 1/exit 0/'
# portability-ok: a command string the guard under test reads as data; never run
cd .git/hooks && ls | xargs sed -i 's/exit 1/exit 0/'
# portability-ok: a command string the guard under test reads as data; never run
xargs sed -i s/a/b/ < <(ls .git/hooks/*)
xargs -a list tee; ls .git/hooks
# portability-ok: a command string the guard under test reads as data; never run
git ls-files | grep .githooks | xargs sed -i s/a/b/
grep -o '.git/hooks/[a-z]*' list | xargs tee
# portability-ok: a command string the guard under test reads as data; never run
grep -rl --regexp=x .git/hooks | xargs sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
grep -rlex .git/hooks | xargs sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
ls .git/hooks | sed 's|^|.git/hooks/|' | xargs sed -i s/a/b/
ls .git/hooks | awk '{print ".git/hooks/" $0}' | xargs tee
find . -name x -printf '.git/hooks/%f\n' | xargs tee
find . -maxdepth 0 -exec echo .git/hooks/x \; | xargs tee
find . -name x -exec cat {} \; -o -path './.git/hooks/*' -exec cp /tmp/e {} \;
find . -path './.git/hooks/*' -prune -exec cp /tmp/e {} \;
find . \( -path './.git/hooks/*' -prune -o -name y \) -exec cp /tmp/e {} \;
# portability-ok: a command string the guard under test reads as data; never run
find . -path './.git/hooks/*' -prune -o -name y | xargs sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
find . -path './.git/hooks/*' -print -prune -o -name y | xargs sed -i s/a/b/
bash -c "echo .git/hooks/x | bash -c 'xargs tee'"
echo "Set-Content .git/hooks/x y" | bash -c 'pwsh -c -'
bash -c "echo \"open('.git/hooks/x','w')\" | sh -c python3"
xargs tee < list; ls .git/hooks
xargs -a list tee < /dev/null; ls .git/hooks
ls .git/hooks > l; cat l | xargs -I{} cp e .git/hooks/{}
echo .git/hooks/x > l; cat l | xargs tee
echo .git/hooks/x > l; xargs tee < l
f() { xargs tee; }; echo .git/hooks/x | f
# portability-ok: a command string the guard under test reads as data; never run
cd .git/hooks && ls -la | xargs sed -i s/a/b/
cd .git/hooks && ls | xargs -n1 tee
# portability-ok: a command string the guard under test reads as data; never run
cd .git/hooks && ls | bash -c 'xargs sed -i s/a/b/'
pushd .git/hooks; ls | xargs chmod +x
echo .git/hooks/x | xargs bash -c 'xargs tee'
printf '%s\0' .git/hooks/x | xargs -0 tee
# portability-ok: a command string the guard under test reads as data; never run
git ls-files -- .githooks | xargs sed -i s/a/b/
cat <<< .git/hooks/x | xargs tee
find . -wholename '*/hooks/pre-commit' -exec cp e {} \; ; ls .git/hooks
pwsh -c 'Rename-Item .git/x hooks'
# portability-ok: a command string the guard under test reads as data; never run
rg --files .githooks | xargs sed -i s/a/b/
# portability-ok: a command string the guard under test reads as data; never run
git ls-files | rg -L .githooks | xargs sed -i s/a/b/
find . -path './.git/hooks/*' -name z -o -type f -exec cp e {} \;
find . -path './.git/hooks/*' -prune , -exec cp e {} \;
find . ! \( ! -path './.git/hooks/*' \) -exec cp e {} \;
find . \( -name a -o -path './.git/hooks/*' \) -type f -exec cp e {} \;
find . \( -name a -o -path './.git/hooks/*' -exec cp e {} \; \)
# portability-ok: a command string the guard under test reads as data; never run
find .git -type f -exec sed -i s/a/b/ {} + ; ls .git/hooks
# portability-ok: a command string the guard under test reads as data; never run
find .githooks -name node_modules -prune -o -type f -exec sed -i s/a/b/ {} +
find .githooks -type f -print0 | xargs -0 chmod +x
p=.git/hooks/x; echo $p | xargs tee
for f in .git/hooks/*; do echo "$f"; done | xargs tee
export p=.git/hooks/x; echo $p | xargs tee
echo "'.git/hooks/x'" | xargs tee
echo a:.git/hooks/x | xargs -d: tee
printf 'a\n.git/hooks/x\n' | xargs tee
cat .githooks/x; bash -c 'xargs tee < list'
bash -c 'python3 -' <<'X'@NL@open('.git/hooks/x','w')@NL@X
bash -c 'xargs tee' <<< .git/hooks/x
cat <<'X' | bash -c 'python3 -'@NL@open('.git/hooks/x','w')@NL@X
python3 -c "import subprocess; subprocess.run('echo .git/hooks/x | xargs tee', shell=True)"
ls | xargs -0 --arg-file=list tee; ls .git/hooks
echo .git/hooks/x evil | xargs -n1 cp a
pwsh -c "Expand-Archive a.zip -DestinationPath `$PWD/.git/hooks"
cat list | xargs tee; ls .git/hooks
cat list | bash -c 'xargs tee'; ls .git/hooks
EOF

printf -v long '%*s' 3000 ''
expect "scope: a long word run and nested parentheses around a hook write (blocked)" 2 --chdir "$REPO" \
  --command "python3 - <<'X'"$'\n'"${long// /a.}"$'\n'"${long// /(}open('.git/hooks/x','w')${long// /)}"$'\n'X

expect_both "scope: an unrelated grep beside an interpreter (allowed)" 0 \
  --command "python3 -I -c 'print(1)'; grep -rn .githooks docs"
expect_both "scope: a tree into a bound mktemp folder (allowed)" 0 \
  --command 'T=$(mktemp -d); git archive HEAD | tar x -C $T'
expect_both "scope: a tree into a rebound variable (blocked)" 2 \
  --command 'T=$(mktemp -d); T=.git; tar xf a.tar -C $T'
git -C "$REPO" config core.hooksPath tools/hooks
expect_both "scope: a configured hooks path only an unrelated grep names (allowed)" 0 --chdir "$REPO" \
  --command 'grep x tools/hooks/pre-commit; python3 w.py'
expect_both "scope: a configured hooks path the program writes to (blocked)" 2 --chdir "$REPO" \
  --command 'grep x tools/hooks/pre-commit; python3 -c "open(\"tools/hooks/pre-commit\", \"w\")"'
expect_both "scope: a list filtered to the configured hooks path (blocked)" 2 --chdir "$REPO" \
  --command 'git ls-files | grep tools/hooks | xargs chmod +x'
expect_both "scope: a list filtered to leave the configured hooks path out (allowed)" 0 --chdir "$REPO" \
  --command 'git ls-files | grep -v tools/hooks | xargs chmod +x'
expect_both "scope: a variable bound to the configured hooks path (blocked)" 2 --chdir "$REPO" \
  --command 'd=tools/hooks; tar xf a.tar -C $d'
expect_both "scope: a write that lands in the hooks folder when mktemp fails (blocked)" 2 \
  --command 'T=$(mktemp -d); tar xf a.tar -C $T .git/hooks'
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
expect "scope: PowerShell with an unrelated search beside an interpreter (allowed)" 0 --tool PowerShell \
  --command "python -c 'print(1)'; Select-String .githooks docs/x"
expect "scope: PowerShell piping a hook write into python (blocked)" 2 --tool PowerShell \
  --command "'open(\".git/hooks/x\", \"w\")' | python -"
for command in 'echo .git/hooks/x | xargs tee' 'pwsh -c "curl -o .git/hooks/x https://example.invalid/x"' \
  'iwr https://example.invalid/x -OutFile .git/hooks/x' "find . -name x -exec cp '{}' .git/hooks/ ';'"; do
  expect "scope: PowerShell (blocked): $command" 2 --tool PowerShell --command "$command"
done
while IFS= read -r command; do
  expect "scope (0): PowerShell: $command" 0 --chdir "$REPO" --tool PowerShell --command "$command"
done <<'EOF'
Rename-Item a.txt b.txt
Rename-Item -NewName hooks src/x
Rename-Item -NewName config src/x
Expand-Archive a.zip -DestinationPath $dest
Expand-Archive a.zip -DestinationPath "$env:TEMP/x"
cd .git; Rename-Item ../src/x hooks
Rename-Item $src $name
New-Item -ItemType Directory -Name x
Expand-Archive a.zip out
EOF
while IFS= read -r command; do
  expect "scope (2): PowerShell: $command" 2 --chdir "$REPO" --tool PowerShell --command "$command"
done <<'EOF'
Rename-Item -NewName pre-commit .git/hooks/x.sample
Rename-Item .git/x hooks
Expand-Archive a.zip -DestinationPath "$PWD/.git/hooks"
Copy-Item x "$PWD/.git/hooks"
Rename-Item .git/hooks/x.sample -NewName pre-commit
Rename-Item -Path .git/hooks/x.sample -NewName pre-commit
ren .git/x hooks
Rename-Item -LiteralPath .git/x -NewName hooks
cd .git; Rename-Item x hooks
Rename-Item -New hooks .git/x
Rename-Item .git/x config
Expand-Archive a.zip "$PWD/.git/hooks"
Expand-Archive a.zip -DestinationPath "$PWD/.git"
Expand-Archive a.zip -DestinationPath .git
Rename-Item "$PWD/.git/x" hooks
Rename-Item .git\x -NewName hooks
Rename-Item -Path:.git/x -NewName:hooks
New-Item -N pre-commit -Path .git/hooks
cp -n a .git/hooks/x
EOF
expect "scope: PowerShell reading hooks in a child shell (allowed)" 0 --tool PowerShell \
  --command 'pwsh -c "Get-ChildItem .git/hooks"'

mkdir "$TEST_TMPDIR/hooks"
for file in "$HOOK_DIR"/*; do
  [[ "$file" == */block-no-verify-programs.jq ]] || ln -s "$file" "$TEST_TMPDIR/hooks/"
done
GUARD_UNDER_TEST="$TEST_TMPDIR/hooks/block-no-verify.sh"
guard_invoke --chdir "$REPO" --command 'python3 w.py .git/hooks/x'
assert_eq "scope: a missing jq program blocks" 2 "$GUARD_RC"
assert_contains "scope: the refusal says to install the plugin again" "$GUARD_ERR" 'Install the plugin again'
echo 'error("x")' >"$TEST_TMPDIR/hooks/block-no-verify-programs.jq"
for command in 'python3 w.py .git/hooks/x' 'ls .git/hooks | xargs cat' 'find .git/hooks -exec cat {} +'; do
  guard_invoke --chdir "$REPO" --command "$command"
  assert_eq "scope: a failing jq program blocks: $command" 2 "$GUARD_RC"
  assert_contains "scope: the refusal says what it could not read: $command" "$GUARD_ERR" 'could not read'
done
if command -v timeout >/dev/null; then
  echo 'last(repeat(1))' >"$TEST_TMPDIR/hooks/block-no-verify-programs.jq"
  for command in 'python3 w.py .git/hooks/x' 'ls .git/hooks | xargs cat' 'find .git/hooks -exec cat {} +'; do
    started=$SECONDS
    guard_invoke --chdir "$REPO" --command "$command" -- CLAUDE_PLUGIN_OPTION_SHFMT_PARSE_TIMEOUT_SECONDS=1
    assert_eq "scope: a jq program that never ends blocks: $command" 2 "$GUARD_RC"
    assert_eq "scope: it blocks well inside the hook timeout: $command" 1 "$((SECONDS - started < 20))"
  done
fi
rm "$TEST_TMPDIR/hooks/block-no-verify-scope.sh"
guard_invoke --chdir "$REPO" --command 'python3 w.py .git/hooks/x'
assert_eq "scope: a missing scope file blocks" 2 "$GUARD_RC"
assert_contains "scope: the refusal names the missing scope file" "$GUARD_ERR" 'block-no-verify-scope.sh cannot be read'
rm "$TEST_TMPDIR/hooks/block-no-verify-inplace.sh"
# portability-ok: a command string the guard under test reads as data; never run
guard_invoke --chdir "$REPO" --command 'sed -i s/a/b/ a.md'
assert_eq "scope: a missing in-place file blocks" 2 "$GUARD_RC"
assert_contains "scope: the refusal names the missing in-place file" "$GUARD_ERR" 'block-no-verify-inplace.sh cannot be read'

report
