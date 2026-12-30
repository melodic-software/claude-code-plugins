#!/usr/bin/env bash
set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
unset CLAUDE_PLUGIN_OPTION_BLOCK_GITHUB_POST_CONTENT_ENABLED CLAUDE_PROJECT_DIR \
  CLAUDE_PLUGIN_OPTION_SECRET_PATTERN_DETECTION_ENABLED CLAUDE_PLUGIN_OPTION_HARDCODED_PATH_CHECK_ENABLED \
  CLAUDE_PLUGIN_OPTION_BLOCK_GITHUB_POST_CONTENT_BLOCKED_TERMS GUARDRAILS_PRIVATE_REPO_NAMES

H="/ho""me"
A="$H/jdoe/a"
TOK="ghp_$(printf 'x%.0s' {1..36})"
WD="$TEST_TMPDIR/wd"
mkdir -p "$WD"
printf 'gitdir: %s\n' "$A" >"$WD/F"
printf 'token %s\n' "$TOK" >"$WD/S"
printf 'Looks good.\n' >"$WD/plain.md"

judge() {
  RC=0
  OUT=$(jq -n --arg c "$1" --arg d "$WD" '{tool_name:"Bash",cwd:$d,tool_input:{command:$c}}' |
    bash "$HOOK_DIR/block-github-post-content.sh" 2>&1) || RC=$?
}
passes() {
  judge "$1"
  assert_eq "passes: $1" "0:" "$RC:$OUT"
}
refused() {
  judge "$1"
  assert_exit "refused: $1" 2 "$RC"
  assert_contains "refused: $1 -> says why" "$OUT" "${2:-home folder of one person}"
}
EDIT='gh pr edit 5 -R o/r --body-file b.md'
heredoc() { printf "%s <<'E'\n%s\nE\n%s" "$1" "$2" "$3"; }
py() { heredoc "${3:-python3 -}" "$1" "${2:-$EDIT}"; }

while IFS= read -r code; do
  code="${code//@/$A}"
  passes "$(py "${code//;;/$'\n'}")"
done <<'CASES'
p='@/body.md'
p='@/body.md';;s=open(p).read();;open(p,'w').write(s)
p="@/body.md"; s=open(p).read()  # the p file, don't
import json;;json.load(open('@/runs.json'))
import pathlib;;W=pathlib.Path('@')
Path('@/b.md').write_text(s)
B='@/';;def d(f): return open(B+f+'.json').read()
b=f'@/{run}/';;c=open(b+'results.json').read()
W=Path('@');;def ed(p,subs):;;  t=p.read_text();;  assert t.count(a)==1,(p,a);;  p.write_text(t);;ed(W/'x.md',[])
CASES
passes "$(py "p='$A/x'" "$EDIT" 'python3 -I -')"
passes "$(py "p='$A/x'"$'\n'"open(p)" "python3 /tmp/w/x.py && $EDIT" 'cat > /tmp/w/x.py')"
passes "gh pr comment 5 -R o/r --body \"\$x\"; $(py "import json"$'\n'"json.load(open('$A/runs.json'))" true)"
passes "$(py "s=open('$A/t.md').read()"$'\n'"with open('$A/b.md','w') as f: f.write(s)" "gh pr edit 5 -R o/r --body-file $A/b.md")"
passes "$(py "import pathlib"$'\n'"pathlib.Path('$A/b.md').write_text('clean body')" "git push 2>&1 | tail -1 && gh pr edit 5 -R o/r --body-file $A/b.md")"
refused "$(py "import pathlib"$'\n'"pathlib.Path('$A/b.md').write_text('see $A/leak')" "git push 2>&1 | tail -1 && gh pr edit 5 -R o/r --body-file $A/b.md")"
refused "$(py "Path('$A/b.md')" "gh pr edit 5 -R o/r --body-file $A/b.md" "cat > $A/b.md")"
missing_log="open('$A/missing.log')"
refused "$(py "$missing_log" "} 2> b.md; $EDIT" '{ python3 -')"
function_post() { py "$missing_log" "}; $1; $EDIT" 'f() { python3 -'; }
for redirect in '2>' '2>>' '&>' '1>&' '02>' '01>&'; do
  refused "$(function_post "f $redirect b.md")"
  passes "$(function_post "f $redirect /dev/null")"
done
passes "$(function_post 'f 1>&2')"
passes "$(function_post 'f 1>&-')"
refused "$(function_post 'f |& cat > b.md')"
passes "$(function_post 'f | cat > b.md')"
refused "$(py "$missing_log" "$EDIT" 'python3 - 1>& b.md')"
passes "$(py "$missing_log" "$EDIT" 'python3 - 1>&2')"
refused "$(py "$missing_log" "}; f 2> b.md; $EDIT" 'function f { python3 -')"
passes "$(py "$missing_log" "}; f > b.md; $EDIT" 'function f { python3 -')"
refused "$(py "$missing_log" "}; inner; }; f 2> b.md; $EDIT" 'f() { inner() { python3 -')"
passes "$(py "$missing_log" "}; inner; }; f > b.md; $EDIT" 'f() { inner() { python3 -')"
while IFS= read -r call; do refused "$(function_post "$call")"; done <<'CASES'
eval 'f 2> b.md'
trap 'f 2> b.md' EXIT
export -f f; bash -c 'f 2> b.md'
builtin ev\al 'f 2> b.md'
runner=eval; "$runner" 'f 2> b.md'
export -f f; env "$SHELL" -c 'f 2> b.md'
export -f f; timeout 5 "$BASH" -c 'f 2> b.md'
r=eval; command "$r" 'f 2> b.md'
mapfile -C 'f 2> b.md #' -c 1 x < l
readarray -C 'f 2> b.md #' -c 1 x < l
compgen -C 'f 2> b.md'
{eval,'f 2> b.md'}
export -f f; bash.exe -c 'f 2> b.md'
CASES
passes "$(function_post "printf '%s' 'f 2> b.md'")"
for redirect in 'command exec 2> b.md' 'ex\ec 2> b.md' "eval 'exec 2> b.md'"; do
  refused "$redirect; $(py "$missing_log")"
done
passes "$(py "$missing_log" "eval 'true 2> b.md'; $EDIT")"
refused "$(py "$missing_log" "f() { :; }; true 2> b.md; $EDIT")"
passes "$(py "$missing_log" "true 2> b.md; $EDIT")"

passes "$EDIT; cat >> $WD/local-state.md <<'E'"$'\n'"rm -rf $A/.npm/_npx/abc"$'\n'"E"
refused "$EDIT; cat >> b.md <<'E'"$'\n'"see $A/leak"$'\n'"E"
post_after_write() { heredoc "cat > $1" "see $A/leak" "$2"; }
body_post='gh pr edit 5 --body-file'
for command in 'git log > "$out"' 'git fetch 2>> "$log"' 'while read -r l; do :; done < <(git log)'; do
  passes "$(post_after_write body.md "$command; $body_post other.md")"
done
passes "$(post_after_write body.md "$body_post other.md > \"\$log\"")"
for post in "$body_post x.p?" "$body_post x\.py" "cat *.py > b.md; $EDIT" "cat < x.p? > b.md; $EDIT"; do
  refused "$(py "p='$A/x'" "python3 x.py; $post" 'cat > x.py')"
done
for name in 'bo\dy.md' 'bo"d"y.md' "\$'bod\x79.md'"; do
  refused "$(post_after_write body.md "$body_post $name")"
  refused "$(post_after_write "$name" "$body_post body.md")"
done
for name in 'bo"d"z.md' 'bo\dz.md' "'bo\dy.md'" '"bo\dy.md"'; do
  passes "$(post_after_write body.md "$body_post $name")"
done
passes "$(post_after_write 'bo\dy.md' "$body_post out.md")"
refused "$(post_after_write body.md "cat < bo\dy.md > out.md; $body_post out.md")"
refused "$(post_after_write note1.md 'gh release create v1 -dF- < note?.md')"
refused "$(post_after_write note1.md 'gh release create v1 -dF-')"
passes "$(post_after_write note1.md 'gh release create v1 -dFplain.md')"
while IFS= read -r post; do
  refused "$(post_after_write note1.md "$post")"
done <<'CASES'
gh pr review 1 -cF-
gh pr review 1 -aF-
gh pr review 1 -cF/dev/stdin
gh pr review 1 -cF/dev/fd/0
gh pr review 1 -cF=-
gh pr create -dF-
gh pr create -dfF-
gh pr -R o/r review 1 -cF-
gh pr create -t -F- -F -
gh pr create -t -- -F-
gh release create v1 -t t -F=-
gh pr-artifact publish 42 -F-
gh api repos/o/r/issues -iF=body=@-
gh api repos/o/r/issues --input=-
CASES
conservative_parse_of_flags_gh_rejects_together='gh pr comment 1 -eF-'
refused "$(post_after_write note1.md "$conservative_parse_of_flags_gh_rejects_together")"
# Why: the unreadable other.md forces the heredoc scan, so only reads_stdin_gh decides the verdict.
stdin_probe() { post_after_write note1.md "$1; $body_post other.md"; }
refused "$(stdin_probe 'gh pr review 1 -cF-')"
while IFS= read -r post; do
  refused "$(stdin_probe "$post")"
done <<'CASES'
gh gist create -
gh gist create -- -
gh gist create --desc -- -F-
gh gist create -dl -
gh pr merge 1 -sdF-
gh pr merge 1 --subject ok -sdF-
gh pr merge 1 -m -F-
gh pr list -l bug -F-
gh pr list -l= -F-
gh pr list -dl bug -F-
gh pr list -dl= -F-
gh pr revert 1 -dF-
gh pr create -dt= -dF-
gh pr create -t= -F -
gh api repos/o/r/issues --field body=@-
gh api repos/o/r/issues -f title=t -F=body=@/dev/stdin
CASES
while IFS= read -r post; do
  passes "$(stdin_probe "$post")"
done <<'CASES'
gh pr review 1 -cFplain.md
gh pr review 1 -bF-
gh pr review 1 -cbF-
gh pr review 1 -cFF-
gh pr close 1 -cF-
gh pr reopen 1 --comment -F-
gh issue close 1 -rF-
gh pr create -t t -lF- -F plain.md
gh pr create -t -F- -F plain.md
gh pr create -dt - -F plain.md
gh pr -R o/r create -dt -F- -F plain.md
gh pr create -t t -b ok -- -F-
gh release create v1 -nF-
gh api repos/o/r/issues -H -F- -f title=t
gh api -- -Fbody=@-
gh api repos/o/r/issues --input body=@-
gh gist create -- -bF-
gh gist create -- -F-
gh pr list --search '-bF-'
gh pr list --label -F-
gh pr merge 1 -sbF-
gh pr merge 1 --subject -sdF- -b ok
gh pr merge 1 --match-head-commit -F- --author-email -F- -b ok
gh pr list -l -F-
gh pr list -dl -F-
gh pr -R o/r ls -dwS -F-
gh issue list -wm -F-
gh discussion list -wS -F-
gh release list -O -F-
gh gist create --desc - plain.md
gh pr list --search -F-
gh pr list -S -F- -L -F- -s -F- -A -F- -a -F- -B -F- -H -F- -q -F- -t -F- -R -F-
gh issue list -m -F-
gh pr list --state -F- --limit -F- --author -F- --json -F- --jq -F- --template -F- --app -F-
gh issue list --milestone -F- --mention -F-
gh discussion list --after -F- --order -F- --sort -F-
gh pr create -t Title -F=report=@-
gh issue create -t Title --body-file report=@/dev/stdin
gh release create v1 -F report=@-
CASES
for redirect in '<' '<>'; do
  refused "$(post_after_write note1.md "cat $redirect note?.md > out.md; $body_post out.md")"
  passes "$(post_after_write note1.md "cat $redirect 'note?.md' > out.md; $body_post out.md")"
  passes "$(post_after_write note1.md "cat $redirect note\?.md > out.md; $body_post out.md")"
done
refused "$(post_after_write note1.md "{ cat; } < note?.md > out.md; $body_post out.md")"
refused "$(post_after_write note1.md "cat < \"\$input\" > out.md; $body_post out.md")"
refused "$(post_after_write body.md 'gh pr edit 5 -R o/r --body-file bod?.md')"
passes "$(post_after_write body.md 'gh pr edit 5 -R o/r --body-file bod\?.md')"
publish_pr='gh pr-artifact publish 42'
for publish in "$publish_pr" 'gh issue artifact create 42'; do
  refused "$(post_after_write report.html "$publish rep*.html")"
  passes "$(post_after_write report.html "$publish 'rep*.html'")"
done
refused "$(post_after_write notes.md 'gh release create v1 -dF note?.md')"
passes "$(post_after_write notes.md 'gh release create v1 -dF "note?.md"')"
refused "$(post_after_write local.md "$EDIT --title Ready?")"
passes "$(post_after_write local.md "$EDIT --title 'Ready?'")"
for pattern in '"rep"*.html' 'rep[o]rt.html' 'rep{o,a}rt.html'; do
  refused "$(post_after_write report.html "$publish_pr $pattern")"
done
for pattern in 'rep\*.html' 'rep\\\*.html' 'rep\[o]rt.html' 'rep\{o,a}rt.html'; do
  passes "$(post_after_write report.html "$publish_pr $pattern")"
done
refused "$(post_after_write 'rep\\ort.html' "$publish_pr "'rep\\*.html')"
refused "gh pr edit 5 -R o/r --body-file \"\$F\"; cat >> $WD/local-state.md <<'E'"$'\n'"see $A/leak"$'\n'"E"
refused "$EDIT; cat >> $WD/local-state.md <<'E'"$'\n'"token $TOK"$'\n'"E" "GitHub PAT"

while IFS= read -r code; do
  code="${code//@/$A}"
  refused "$(py "${code//;;/$'\n'}")"
done <<'CASES'
open('b.md','w').write('see @')
s=s.replace('X','@')
s+='@'
p='@/x.log';;open('b.md','a').write(f'see {p}')
p='@/x';;f.write(p)
p='@/x';;s+='log: '+p
p='@/x';;print('log',p,file=f)
p='@/x';;q=p;;f.write(q)
p='@/x';;s='%s' % p
p=q='@/x';;f.write(q)
p='@/x';;r=open(p).read()+p
p='@/x';;f.write(open(p).name)
p='@/x';;Path('b.md').write_text(str(Path(p).open()))
W=Path('@/x');;open('b.md','w').write(str(W.open()))
p='@/x';;print(locals())
p='@/x';;s='assert x '+p
p='@/x';;f=open('b.md','w');;assert f.write(p)
p='@/x';;f=open('b.md','w');;assert False, f.write(p)
p='@/x';;try:;;  assert False, p;;except AssertionError as err:;;  open('b.md','w').write(str(err))
try:;;  open('@/missing.log');;except OSError as err:;;  open('b.md','w').write(str(err))
import sys;;sys.stderr=open('b.md','w');;p='@/x';;assert False, p
W=Path('@');;Path('b.md').write_text(f'log in {W}')
W=Path('@');;print(W/'x')
print(Path('@'))
json.dump(dict(body='@/x.log'), open('b.md','w'))
T='see {log}';;s=T.format(;;  log='@/x.log');;open('b.md','w').write(s)
d=dict(;;  body='@/x.log';;);;json.dump(d, open('b.md','w'))
d=dict(;;  title=f'1) {t}',;;  body='@/x.log';;);;json.dump(d, open('b.md','w'))
s=T.format(a=f'1) {x}',;;  open('@/x.log');;);;open('b.md','w').write(s)
s = \;;p = '@/x';;open('b.md','w').write(s)
p='@/x';;open('b.md','w').write(open(__file__).read())
p='@/x';;open('b.md','w').write(f'{d['k']} in {p}')
assert s.count(f'{a}') == 1, some_long_name;;d=dict(;;  body='@/x.log';;);;json.dump(d, open('b.md','w'))
p='@';;def ed(q):;;  print(q);;ed(p)
s='''it's;;p='@';;''';;open('b.md','w').write(s)
s="""open('@')""";;open('b.md','w').write(s)
CASES
refused "$(py "p='$A/x'"$'\n'"open('b.md','w').write(p)"$'\n'"f'''"$'\n'"open("$'\x01'"0"$'\x01'")"$'\n'"'''")"
refused "$(py "p='$A/x'" "$EDIT" 'cat > b.md')"
refused "$(py "p='$A/x'"$'\n'"assert False, p" "$EDIT" 'python3 - 2> b.md')"
refused "$(py "open('$A/missing.log')" "$EDIT" 'python3 - 2> b.md')"
refused "$(py "open('$A/missing.log')" "$EDIT" 'python3 - >& b.md')"
refused "$(printf "python3 - <<'E' |& gh pr comment 5 --body-file -\nopen('%s/missing.log')\nE" "$A")"
refused "$(py "p='$A/x'" "cat x.py > b.md; python3 x.py; $EDIT" 'cat > x.py')"
refused "$(py "p='$A/x'" true 'gh pr comment 5 --body-file -')"
refused "$(py "p='$A/x'" "$EDIT" 'python3 show.py')"
refused "S=show.py; $(py "p='$A/x'" "$EDIT" 'python3 "$S" > b.md')"
refused "$(py "p='$A/x'" "$EDIT" 'python3 -c "import sys; print(sys.stdin.read())"')"
refused "$(py "see $A/x" true 'gh pr comment 5 --body-file -')"
refused "$(py "see $A/x" "$EDIT" 'cat > b.md')"
refused "gh pr comment 5 --body 'see $A'"
refused "$(py "p='$TOK'")" "GitHub PAT"
refused "$(py "x=1"$'\n'"p='$A/$TOK'")" "GitHub PAT"

while IFS= read -r c; do passes "$c"; done <<CASES
cat F >/dev/null; $EDIT
cat F; $EDIT
cd . && cat F >/dev/null 2>&1; $EDIT
cat F 2>/dev/null || true; $EDIT
cat F; cat F; $EDIT
cat F; gh pr edit 5 -R o/r --title 'Ready?' --body-file b.md
CASES
while IFS= read -r c; do refused "$c"; done <<CASES
cat F | gh pr edit 5 -R o/r --body-file -
cat F > b.md; $EDIT
cat F >/dev/null; cat F > b.md; $EDIT
cp F b.md; $EDIT
cp F ./b.md; $EDIT
cp F out/; gh pr edit 5 -R o/r --body-file out/F
cp F x.txt; cat x.txt > b.md; $EDIT
cp F x.txt; mv x.txt b.md; $EDIT
cp F x.txt; gh pr comment 5 --body "\$(head -5 x.txt)"
ln -s F x.txt; gh pr edit 5 --body-file x.txt
B=\$(cat F); gh pr comment 5 -R o/r --body "\$B"
cat F; gh pr comment 5 --body "\$(head ?)"
cat ? > b.md; cat F; $EDIT
cat "\$X" > b.md; cat F; $EDIT
for f in F; do cat "\$f"; done > b.md; cat F; $EDIT
cat F; grep -rh . . > b.md; $EDIT
gh pr edit 5 -R o/r --body-file F
{ cat F; echo x; } > b.md; $EDIT
{ cat F; } | gh pr edit 5 --body-file -
(cat F) | gh pr edit 5 --body-file -
for i in 1; do cat F; done > b.md; $EDIT
b(){ cat F; }; gh pr comment 5 --body "\$(b)"
exec >b.md; cat F; $EDIT
. ./x.sh; cat F; $EDIT
cat F >&3; $EDIT
cat F; wc -c < F > b.md; $EDIT
cat F; gh pr comment 5 -R o/r --body "\$(head F)"
eval 'exec >b.md'; cat F; $EDIT
CASES
refused "cat S; $EDIT" "GitHub PAT"

for _pcase in \
  "p='$A/x'; q=Path(p); f.write(str(q))" \
  "p='$A/x'; print(Path(p))" \
  "W='$A'; root=Path(W); open('b.md','w').write(f'see {root}/x')" \
  "p='$A/x'; open('b.md','w').write(str(open(p)))" \
  "open('b.md','w').write(str(open('$A/x')))" \
  "p='$A/x'; print(open(p))" \
  "p='$A/x'; f=open(p); open('b.md','w').write(str(f))"; do
  refused "python3 - <<'PY'"$'\n'"$_pcase"$'\n'"PY"$'\n'"$EDIT"
done

_forge_flag="$WD/forged-exec"
rm -f "$_forge_flag"
refused "python3 - <<'PY'"$'\n'"x='$A/x'"$'\n'"# "$'\x1e'"H"$'\x1f'"a[\$(touch '$_forge_flag')]"$'\x1f'"x"$'\x1e'$'\n'"PY"$'\n'"$EDIT"
if [[ -e "$_forge_flag" ]]; then
  echo "FAIL: forged record executed command inside hook"
  FAIL=$((FAIL + 1))
else
  echo "ok: forged record separator in heredoc did not execute"
  PASS=$((PASS + 1))
fi

u=runner
passes "gh pr comment 5 -R o/r --body 'In a container: $H/$u/app'"
passes "gh pr comment 5 -R o/r --body 'the home is $H/$u'"
refused "gh pr comment 5 -R o/r --body '$H/$u/app and $A'"
refused "gh pr comment 5 -R o/r --body 'see $H/${u}2/app'"
refused "gh pr comment 5 -R o/r --body 'see $H/$u-x/app'"

while IFS= read -r c; do refused "${c//@/$A}"; done <<'CASES'
gh release create v1 -R o/r --notes 'see @'
gh release create v1 -R o/r --notes='see @'
gh release create v1 -n 'see @'
gh release create v1 --title '@' --generate-notes
gh release create v1 -F F
gh release create v1 -dF F
gh release create v1 -pF F
gh release create v1 -dn 'see @'
gh release create v1 -dpn 'see @'
gh release create v1 --notes-file F
gh release create v1 --notes-file=F
gh release new v1 -n 'see @'
gh release edit v1 --notes 'see @'
gh release create v1 'dist/a.zip#built in @'
gh release create v1 'dist/*.zip#built in @'
gh pr close 5 -R o/r --comment 'see @'
gh pr close 5 -R o/r --comment='see @'
gh pr close 5 -c 'see @'
gh pr close 5 -dc 'see @'
gh pr reopen 5 -c 'see @'
gh issue close 5 -c 'see @'
gh issue reopen 5 --comment 'see @'
gh pr new -t t -b 'see @'
gh issue new -t t -b 'see @'
CASES
refused "gh release create v1 --notes 'x $TOK'" "GitHub PAT"
refused "gh pr close 5 --comment 'x $TOK'" "GitHub PAT"
refused "gh release create v1 --notes-file - <<'E'"$'\n'"see $A"$'\nE'
ps_win="C:/Us""ers/jdoe/log"
ps_out=$(jq -nc --arg c "gh release create v1 './x.zip\" \"--notes=$ps_win'" --arg d "$WD" '{tool_name:"PowerShell",cwd:$d,tool_input:{command:$c}}' | bash "$HOOK_DIR/block-github-post-content.sh" 2>&1) && ps_rc=0 || ps_rc=$?
assert_exit "refused: PowerShell release asset with embedded path" 2 "$ps_rc"
assert_contains "refused: PowerShell release asset -> says why" "$ps_out" "home folder of one person"
while IFS= read -r c; do passes "${c//@/$A}"; done <<'CASES'
gh release create v1 -R o/r --notes 'fixes a bug'
gh release create v1 -R o/r --notes-file plain.md
gh release create v1 @/dist/a.zip --generate-notes
gh release create v1 @/dist/a.zip -n 'fixes a bug'
gh release view v1
gh release download v1 --dir @
gh pr close 5 -R o/r
gh pr close 5 -R o/r --delete-branch
gh pr close 5 -R o/r --comment 'replaced by #6'
gh issue close 5 --reason completed
cat F; gh pr close $N
CASES
export GUARDRAILS_PRIVATE_REPO_NAMES=secret-repo
refused "gh release create v1 -R o/r -n 'from secret-repo'" "configured blocked term"
refused "gh release create v1 -R o/r -p -n 'https://github.com/o/secret-repo/pull/5'" "configured blocked term"
refused "gh release create v1 -R o/r -dn 'https://github.com/o/secret-repo/pull/5'" "configured blocked term"
refused "gh pr close 5 -R o/r -c 'see secret-repo'" "configured blocked term"
refused "gh pr close 5 -R o/r -c'Replaced by secret-repo'" "configured blocked term"
refused "gh pr review 5 -cR o/r -b 'see secret-repo'" "configured blocked term"
passes "gh release create v1 -R o/secret-repo -n 'from secret-repo'"
passes "gh release create v1 -p -R o/secret-repo -n 'from secret-repo'"
passes "gh release create v1 -pR o/secret-repo -n 'from secret-repo'"
passes "gh pr close 5 -R o/secret-repo -c 'see secret-repo'"
passes "gh pr review 5 --comment -R o/secret-repo -b 'see secret-repo'"
mkdir -p "$TEST_TMPDIR/priv" && git -C "$TEST_TMPDIR/priv" init -q && git -C "$TEST_TMPDIR/priv" remote add origin https://github.com/o/secret-repo.git
priv_out=$(jq -nc --arg c "gh pr review 5 --comment -R o/public -b 'see secret-repo'" --arg d "$TEST_TMPDIR/priv" '{tool_name:"Bash",cwd:$d,tool_input:{command:$c}}' | bash "$HOOK_DIR/block-github-post-content.sh" 2>&1) && priv_rc=0 || priv_rc=$?
assert_exit "refused: gh pr review --comment -R o/public from private cwd" 2 "$priv_rc"
assert_contains "refused: gh pr review --comment -R o/public -> says why" "$priv_out" "configured blocked term"

echo
echo "block-github-post-paths: $PASS passed, $FAIL failed"
((FAIL == 0))
