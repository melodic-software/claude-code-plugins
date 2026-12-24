#!/usr/bin/env bash
# test-scope: lib/git-hooks/check-lib.sh lib/git-hooks/standards-check-lib.sh lib/git-hooks/missing-tool.sh lib/git-hooks/changed-ranges.awk lib/git-hooks/nul-blob-paths.awk
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG CLAUDECODE AI_AGENT
unset GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT "${!GIT_CONFIG_KEY_@}" "${!GIT_CONFIG_VALUE_@}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="$HERE/check-lib.sh"
WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/no-global" GIT_CONFIG_NOSYSTEM=1

PASS=0
FAIL=0
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}
expect() {
  if [[ "$2" == "$3" ]]; then ok "$1"; else fail "$1: want [$2] got [$3]"; fi
}

n=0
new_repo() {
  n=$((n + 1))
  local r="$WORK/r$n"
  git init -q -b main "$@" "$r"
  git -C "$r" config user.name t
  git -C "$r" config user.email t@example.invalid
  REPO="$r"
}

in_repo() {
  local repo="$1" event="$2" snippet="$3"
  shift 3
  (cd "$repo" && bash -c "lib='$LIB'; . '$LIB'; checks_init $event \"\$@\" || exit 9; $snippet" checks "$@")
}

nul_list() { tr '\0' '\n'; }

seeded_repo() {
  new_repo
  printf '%s\n' "${2:-seed}" >"$REPO/${1:-seed.txt}"
  git -C "$REPO" add .
  git -C "$REPO" commit -q -m seed
}

seed_topic() {
  printf 'base\n' >"$REPO/f.txt"
  git -C "$REPO" add f.txt
  git -C "$REPO" commit -q -m base
  git -C "$REPO" remote add origin "$1"
  git -C "$REPO" push -q origin main 2>/dev/null
  git -C "$REPO" fetch -q origin
  base_sha="$(git -C "$REPO" rev-parse HEAD)"
  git -C "$REPO" switch -q -c topic
  printf 'base\nmore\n' >"$REPO/f.txt"
  git -C "$REPO" commit -q -am more
  topic_sha="$(git -C "$REPO" rev-parse HEAD)"
}

push_ref() { printf 'refs/heads/%s %s refs/heads/%s %s\n' "$1" "$2" "$1" "$3"; }
push_tip() { push_ref main "$(git -C "$1" rev-parse HEAD)" "$(git -C "$1" rev-parse HEAD~1)"; }

tool_failed() {
  printf '1|checks: %s exited 2 while %s, so this change was not fully checked; fix that failure, then %s again' "$1" "$2" "${3:-commit}"
}

show_ranges='checks_changed_lines; cat "$CHECKS_TMP/ranges"'
count_ranges='checks_changed_lines; printf "%s|" "$(grep -c . "$CHECKS_TMP/ranges")"; grep -q "^bin.dat" "$CHECKS_TMP/ranges" && echo yes || echo no'

new_repo
R="$REPO"
printf 'one\ntwo\nthree\n' >"$R/a.txt"
printf 'keep\n' >"$R/gone.txt"
git -C "$R" add a.txt gone.txt
git -C "$R" commit -q -m seed
printf 'one\nTWO\nthree\nfour\n' >"$R/a.txt"
printf 'new\n' >"$R/b c.md"
git -C "$R" rm -q gone.txt
git -C "$R" add a.txt "b c.md"
expect "pre-commit files: added and modified, not deleted" $'a.txt\nb c.md' "$(in_repo "$R" pre-commit 'checks_files' | nul_list)"
expect "pre-commit ranges: one line per added hunk, a path with a space" \
  $'a.txt\t2\t2\na.txt\t4\t4\nb c.md\t1\t1' \
  "$(in_repo "$R" pre-commit "$show_ranges")"
expect "filter keeps a finding on a changed line only" \
  'a.txt:4: x' \
  "$(in_repo "$R" pre-commit 'checks_changed_lines; printf "a.txt:1: x\na.txt:4: x\nother:4: x\n" | checks_filter_findings')"

seeded_repo converted.md one
printf 'converted.md diff=upper\n' >"$REPO/.gitattributes"
git -C "$REPO" config diff.upper.textconv "sh -c 'echo converted; cat \"\$1\"' -"
printf 'one\ntwo\n' >"$REPO/converted.md"
git -C "$REPO" add .
expect "pre-commit ranges: a textconv driver does not move the line numbers" $'.gitattributes\t1\t1\nconverted.md\t2\t2' \
  "$(in_repo "$REPO" pre-commit "$show_ranges")"

for spoiled in {missing,empty}\ {missing-tool.sh,changed-ranges.awk,nul-blob-paths.awk}; do
  part="${spoiled#* }"
  copies="$WORK/$spoiled"
  mkdir "$copies"
  cp "$HERE"/{check-lib,standards-check-lib,missing-tool}.sh "$HERE"/*.awk "$copies"
  rm "$copies/$part"
  [[ "$spoiled" == missing* ]] || : >"$copies/$part"
  stopped="$(
    LIB="$copies/check-lib.sh" in_repo "$REPO" pre-commit 'echo ran' 2>&1
    echo "exit $?"
  )"
  expect "a copy with $part ${spoiled% *} stops, names the folder and states the plugin repair" "yes" \
    "$([[ "$stopped" == "checks: $part is missing or empty in $copies, so this check did not run. Fix: "*'for an installed plugin, uninstall that plugin and install it again. Not a fix: skipping the hook or writing the file by hand.'$'\nexit 1' ]] && echo yes || echo "$stopped")"
  cp "$HERE/$part" "$copies"
  expect "restoring $part clears that" ran "$(LIB="$copies/check-lib.sh" in_repo "$REPO" pre-commit 'echo ran' 2>&1)"
done

new_repo
V="$REPO"
printf 'one\ntwo\nthree\nfour\nfive\n' >"$V/moved.md"
printf 'alpha\nbeta\ngamma\ndelta\nepsilon\n' >"$V/edited.md"
printf 'x\ny\n' >"$V/chmod.sh"
printf 'copy me\nplease\n' >"$V/orig.md"
git -C "$V" add .
git -C "$V" commit -q -m seed
git -C "$V" mv moved.md dir-moved.md
git -C "$V" mv edited.md dir-edited.md
printf 'zeta\n' >>"$V/dir-edited.md"
git -C "$V" mv chmod.sh dir-chmod.sh
chmod +x "$V/dir-chmod.sh"
git -C "$V" add --chmod=+x dir-chmod.sh
git -C "$V" add dir-edited.md
expect "pre-commit files: an exact rename is left out; an edited or mode-changed rename stays" \
  $'dir-chmod.sh\ndir-edited.md' "$(in_repo "$V" pre-commit 'checks_files' | nul_list | sort)"
expect "pre-commit files --include-exact-renames: the same bytes as git's --name-only list" \
  "$(git -C "$V" -c core.quotePath=false diff --cached --no-color --no-ext-diff --name-only --diff-filter=ACMR -z -- | od -c)" \
  "$(in_repo "$V" pre-commit 'checks_files --include-exact-renames' | od -c)"
expect "worktree files --include-exact-renames: the exact rename is listed" $'dir-chmod.sh\ndir-edited.md\ndir-moved.md' \
  "$(in_repo "$V" pre-commit 'checks_files --include-exact-renames' --worktree | nul_list | sort)"
expect "pre-commit ranges: an edited rename counts only its edited line" $'dir-edited.md\t6\t6' \
  "$(in_repo "$V" pre-commit "$show_ranges")"
expect "worktree files: an exact rename is left out" $'dir-chmod.sh\ndir-edited.md' \
  "$(in_repo "$V" pre-commit 'checks_files' --worktree | nul_list | sort)"
git -C "$V" commit -q -m moves
expect "pre-push files: an exact rename in the pushed range is left out" $'dir-chmod.sh\ndir-edited.md' \
  "$(push_tip "$V" |
    in_repo "$V" pre-push 'checks_files' origin url | nul_list | sort)"
expect "pre-push ranges: an edited rename counts only its edited line" $'dir-edited.md\t6\t6' \
  "$(push_tip "$V" |
    in_repo "$V" pre-push "$show_ranges" origin url)"
cp "$V/orig.md" "$V/copied.md"
printf 'edited\n' >>"$V/orig.md"
git -C "$V" add copied.md orig.md
git -C "$V" config diff.renames copies
expect "copy fixture: git reports the copy as an exact copy" C100 \
  "$(git -C "$V" diff --cached --name-status | cut -f1 | grep '^C')"
expect "pre-commit files: an exact copy is still listed" $'copied.md\norig.md' \
  "$(in_repo "$V" pre-commit 'checks_files' | nul_list | sort)"

new_repo
N="$REPO"
pad="$(printf '%*s' 60 '' | tr ' ' p)"
for ((i = 1; i <= 1500; i++)); do printf 'x\n' >"$N/$pad$i.txt"; done
git -C "$N" add .
find "$N" -maxdepth 1 -name "${pad}1*.txt" -delete
expect "files: a checks_files call inside a loop reading checks_files leaves both lists whole" "1500|888" \
  "$(in_repo "$N" pre-commit 'outer=0 inner=0; while IFS= read -r -d "" f; do outer=$((outer + 1)); if ((outer == 1)); then CHECKS_MODE=worktree; while IFS= read -r -d "" g; do inner=$((inner + 1)); done < <(checks_files); CHECKS_MODE=pre-commit; fi; done < <(checks_files); echo "$outer|$inner"')"

seeded_repo f.txt $'one\ntwo\n-- a/old\nfour\nfive\nsix'
H="$REPO"
printf 'one\n++ b/other\nfour\nfive\nsecret\n' >"$H/f.txt"
printf 'x\n' >"$H/g.txt"
git -C "$H" add f.txt g.txt
expect "pre-commit ranges: an added '++ b/' line is content, not a file header" \
  $'f.txt\t2\t2\nf.txt\t5\t5\ng.txt\t1\t1' \
  "$(in_repo "$H" pre-commit "$show_ranges")"
expect "filter: a finding after an added '++ b/' line stays with the real file" \
  'f.txt:5: x' \
  "$(in_repo "$H" pre-commit 'checks_changed_lines; printf "f.txt:5: x\nother:5: x\n" | checks_filter_findings')"
git -C "$H" config diff.interHunkContext 5
expect "pre-commit ranges: a diff.interHunkContext setting fuses no hunks" \
  $'f.txt\t2\t2\nf.txt\t5\t5\ng.txt\t1\t1' \
  "$(in_repo "$H" pre-commit "$show_ranges")"

new_repo
W="$REPO"
printf 'if x; then\n# keep\nrun  a\nfi\nlast\n' >"$W/f.sh"
printf '# from g\n' >"$W/g.sh"
git -C "$W" add f.sh g.sh
git -C "$W" commit -q -m seed
printf 'if x; then\n    # keep\n    run a\nfi\n' >"$W/f.sh"
git -C "$W" add f.sh
expect "pre-commit ranges: without --skip-reindent a reindented line is added" $'f.sh\t2\t3' \
  "$(in_repo "$W" pre-commit "$show_ranges")"
expect "pre-commit ranges: --skip-reindent drops a reindent, not a change inside the line" $'f.sh\t3\t3' \
  "$(in_repo "$W" pre-commit 'checks_changed_lines --skip-reindent; cat "$CHECKS_TMP/ranges"')"
expect "pre-commit ranges: --skip-reindent writes to the file it names" $'f.sh\t3\t3|f.sh\t2\t3' \
  "$(in_repo "$W" pre-commit 'checks_changed_lines --skip-reindent "$CHECKS_TMP/r2"; checks_changed_lines; printf "%s|%s" "$(cat "$CHECKS_TMP/r2")" "$(cat "$CHECKS_TMP/ranges")"')"
printf 'x=1\n' >"$W/f.sh"
git -C "$W" add f.sh
git -C "$W" commit -q -m inner
printf 'x = 1\n' >"$W/f.sh"
git -C "$W" add f.sh
expect "pre-commit ranges: --skip-reindent still adds a line whose inner whitespace changed" $'f.sh\t1\t1' \
  "$(in_repo "$W" pre-commit 'checks_changed_lines --skip-reindent; cat "$CHECKS_TMP/ranges"')"
printf 'if x; then\n# keep\nrun  a\nfi\nlast\n' >"$W/f.sh"
git -C "$W" add f.sh
git -C "$W" commit -q -m reseed
printf 'last\nif x; then\n    # keep\n    # keep\n    # new\n    run b\nfi\n# from g\n' >"$W/f.sh"
: >"$W/g.sh"
git -C "$W" add f.sh g.sh
expect "pre-commit ranges: a copy, a new or reworded line and a line from another file are added" \
  $'f.sh\t4\t6\nf.sh\t8\t8' \
  "$(in_repo "$W" pre-commit 'checks_changed_lines --skip-reindent; cat "$CHECKS_TMP/ranges"')"

printf 'one\nTWO\nthree\nfour\nfive\n' >"$R/a.txt"
expect "partly-staged: a file with unstaged changes is detected" yes \
  "$(in_repo "$R" pre-commit 'checks_partly_staged a.txt && echo yes || echo no')"
expect "partly-staged: a fully staged file is not" no \
  "$(in_repo "$R" pre-commit 'checks_partly_staged "b c.md" && echo yes || echo no')"

expect "partly-staged refusal: the contract line and a non-zero status" \
  "a.txt: partly staged; format it or stage it fully, then commit|1" \
  "$(in_repo "$R" pre-commit 'checks_refuse_partly_staged; echo "|$?"' 2>&1 | tr -d '\n')"
git -C "$R" add a.txt
expect "partly-staged refusal: fully staged files pass" "|0" \
  "$(in_repo "$R" pre-commit 'checks_refuse_partly_staged; echo "|$?"' 2>&1 | tr -d '\n')"
printf 'one\nTWO\nthree\nfour\n' >"$R/a.txt"
git -C "$R" add a.txt
printf 'one\nTWO\nthree\nfour\nfive\n' >"$R/a.txt"

printf 'loose\n' >"$R/untracked.txt"
expect "worktree files: tracked changes against HEAD plus untracked" $'a.txt\nb c.md\nuntracked.txt' \
  "$(in_repo "$R" pre-commit 'checks_files' --worktree | nul_list | sort)"
expect "worktree ranges: the unstaged line counts, an untracked file is whole" \
  $'a.txt\t2\t2\na.txt\t4\t5\nb c.md\t1\t1\nuntracked.txt\t1\t2147483647' \
  "$(in_repo "$R" pre-commit "$show_ranges" --worktree)"

new_repo
U="$REPO"
printf 'first\n' >"$U/x.txt"
git -C "$U" add x.txt
expect "pre-commit on an unborn branch sees the first file" $'x.txt\t1\t1' \
  "$(in_repo "$U" pre-commit "$show_ranges")"
expect "worktree mode on an unborn branch sees the first file" 'x.txt' \
  "$(in_repo "$U" pre-commit 'checks_files' --worktree | nul_list | sort -u)"

new_repo
B="$REPO"
printf 'bin\0ary\nline\n' >"$B/blob.dat"
printf 'text\n' >"$B/t.md"
printf 'hidden.yml -diff\n' >"$B/.gitattributes"
printf 'key: value\n' >"$B/hidden.yml"
git -C "$B" add blob.dat t.md .gitattributes hidden.yml
expect "pre-commit ranges: a binary file (NUL) staged beside text files is dropped" \
  $'.gitattributes\t1\t1\nhidden.yml\t1\t1\nt.md\t1\t1' \
  "$(in_repo "$B" pre-commit 'checks_changed_lines; sort "$CHECKS_TMP/ranges"')"
expect "pre-commit filter: a finding in a binary file is not reported" 't.md:1: x' \
  "$(in_repo "$B" pre-commit 'checks_changed_lines; printf "blob.dat:1: x\nt.md:1: x\n" | checks_filter_findings')"
expect "pre-commit ranges: a text file with a -diff attribute is still scanned" yes \
  "$(in_repo "$B" pre-commit 'checks_changed_lines; grep -q "^hidden.yml	1	1$" "$CHECKS_TMP/ranges" && echo yes || echo no')"
printf 'loose\0bin\n' >"$B/loose.dat"
expect "worktree ranges: an untracked binary file is dropped" no \
  "$(in_repo "$B" pre-commit 'checks_changed_lines; grep -q "^loose.dat" "$CHECKS_TMP/ranges" && echo yes || echo no' --worktree)"

new_repo
E="$REPO"
printf 'text\n' >"$E/a.txt"
{
  printf '%*s' 7999 '' | tr ' ' a
  printf '\0\nmore\n'
} >"$E/edge.dat"
{
  printf '%*s' 8000 '' | tr ' ' a
  printf '\0\n'
} >"$E/late.txt"
printf 'x\n\0' >"$E/endnul.dat"
printf 'tw\0in\n' >"$E/twin1.dat"
cp "$E/twin1.dat" "$E/twin2.dat"
{
  printf '\0'
  printf '%*s' 20000 '' | tr ' ' b
  printf '\n'
} >"$E/big.dat"
printf 'last\n' >"$E/z.txt"
printf 'ctl\001x\n' >"$E/ctl.txt"
{
  printf '%*s' 7999 '' | tr ' ' c
  printf '\n'
} >"$E/exact.txt"
printf '\143af\303\251 \342\202\254\n' >"$E/utf8.txt"
printf 'hi\303\251\377\0\n' >"$E/high.dat"
git -C "$E" add .
link_blob="$(printf 'tar\0get' | git -C "$E" hash-object -w --stdin)"
git -C "$E" update-index --add --cacheinfo "120000,$link_blob,link"
expect "pre-commit ranges: each staged head is judged on its own first 8000 bytes" \
  $'a.txt\t1\t1\nctl.txt\t1\t1\nexact.txt\t1\t1\nlate.txt\t1\t1\nlink\t1\t1\nutf8.txt\t1\t1\nz.txt\t1\t1' \
  "$(in_repo "$E" pre-commit 'checks_changed_lines; LC_ALL=C sort "$CHECKS_TMP/ranges"')"

TEXTMODE_SHIMS="$WORK/textmode-shims"
mkdir "$TEXTMODE_SHIMS"
awk_bin="$(command -v awk)"
cat >"$TEXTMODE_SHIMS/awk" <<EOF
#!/bin/sh
case " \$* " in
*" BINMODE=rw "*) exec '$awk_bin' "\$@" ;;
esac
tr -d '\r' | '$awk_bin' "\$@"
EOF
chmod +x "$TEXTMODE_SHIMS/awk"
new_repo
C="$REPO"
printf '*.txt -text\n*.dat -text\n' >"$C/.gitattributes"
printf 'ab\r\ncd\r\n' >"$C/crlf.txt"
printf 'x\r\n\0y\r\n' >"$C/nul.dat"
printf 'tail\r\n' >"$C/z.txt"
git -C "$C" add .
crlf_probe='printf "crlf.txt\t1\t2\nnul.dat\t1\t2\nz.txt\t1\t1\n" >"$CHECKS_TMP/r"; checks_nul_blobs "$CHECKS_TMP/r" "$CHECKS_TMP/o" 2 ls-files -s; echo "rc=$?"; cat "$CHECKS_TMP/o"'
expect "binary test: CRLF blobs with no NUL pass and a NUL blob is still reported" $'rc=0\nnul.dat' \
  "$(in_repo "$C" pre-commit "$crlf_probe" 2>&1)"
expect "binary test: an awk that strips CR in text mode still counts CRLF blob bytes" $'rc=0\nnul.dat' \
  "$(PATH="$TEXTMODE_SHIMS:$PATH" in_repo "$C" pre-commit "$crlf_probe" 2>&1)"

LOGSHIMS="$WORK/logshims"
mkdir "$LOGSHIMS"
for t in awk cat git tr; do
  printf '#!/bin/sh\necho %s >>"$LAUNCH_LOG"\nexec %s "$@"\n' "$t" "$(command -v "$t")" >"$LOGSHIMS/$t"
  chmod +x "$LOGSHIMS/$t"
done
launches() {
  local repo="$1" event="$2" log="$WORK/launch.log"
  shift 2
  : >"$log"
  PATH="$LOGSHIMS:$PATH" LAUNCH_LOG="$log" in_repo "$repo" "$event" 'checks_changed_lines' "$@" >/dev/null 2>&1
  grep -c . "$log"
}
many_paths() {
  local i
  seeded_repo
  for ((i = 1; i <= $1; i++)); do printf 'line %s\n' "$i" >"$REPO/f$i.txt"; done
  printf 'b\0in\n' >"$REPO/bin.dat"
  git -C "$REPO" add .
}
push_head() {
  git -C "$1" commit -q -m many
  push_tip "$1"
}
many_paths 3
FEW="$REPO"
many_paths 40
MANY="$REPO"
expect "pre-commit: the binary test's launches do not grow with the path count" \
  "$(launches "$FEW" pre-commit)" "$(launches "$MANY" pre-commit)"
expect "pre-commit: with 40 text files, every text file keeps its line and the binary drops" "40|no" \
  "$(in_repo "$MANY" pre-commit "$count_ranges")"
expect "worktree: the binary test's launches do not grow with the path count" \
  "$(launches "$FEW" pre-commit --worktree)" "$(launches "$MANY" pre-commit --worktree)"
FEW_PUSH="$(push_head "$FEW")"
MANY_PUSH="$(push_head "$MANY")"
expect "pre-push: the binary test's launches do not grow with the path count" \
  "$(printf '%s\n' "$FEW_PUSH" | launches "$FEW" pre-push origin url)" \
  "$(printf '%s\n' "$MANY_PUSH" | launches "$MANY" pre-push origin url)"
expect "pre-push: with 40 text files, every text file keeps its line and the binary drops" "40|no" \
  "$(printf '%s\n' "$MANY_PUSH" | in_repo "$MANY" pre-push "$count_ranges" origin url)"

new_repo
ONE="$REPO"
printf 'text\n' >"$ONE/t.txt"
git -C "$ONE" add t.txt
launch_count() {
  local log="$WORK/launch.log" ran n
  : >"$log"
  ran="$(PATH="$LOGSHIMS:$PATH" LAUNCH_LOG="$log" in_repo "$ONE" pre-commit ': >"$LAUNCH_LOG"; '"$1"' && echo ran' 2>/dev/null)"
  n="$(grep -c . "$log")"
  if [[ "$ran" == ran ]] && ((n >= 1 && n <= $2)); then echo yes; else echo "no ($ran|$n)"; fi
}
expect "pre-commit: one staged text file lists its changed lines in 1 to 7 launches of awk, cat, git and tr" yes \
  "$(launch_count 'checks_changed_lines && [[ -s "$CHECKS_TMP/ranges" ]]' 7)"
expect "pre-commit: checks_regular_file judges a staged regular file in at most 1 launch" yes \
  "$(launch_count 'checks_regular_file t.txt' 1)"

seeded_repo
LONG="$REPO"
printf -v long_stem '%0110d' 0
for ((i = 1; i <= 300; i++)); do printf 'line\n' >"$LONG/$long_stem$i.txt"; done
git -C "$LONG" add .
expect "pre-commit: 300 changed text files and no binary keep all 300 lines" "300|no" \
  "$(in_repo "$LONG" pre-commit "$count_ranges" 2>&1)"
printf 'b\0in\n' >"$LONG/bin.dat"
git -C "$LONG" add bin.dat
expect "pre-commit: paths too long for one command line still drop the binary and keep 300 lines" "300|no" \
  "$(in_repo "$LONG" pre-commit "$count_ranges" 2>&1)"
LONG_PUSH="$(push_head "$LONG")"
expect "pre-push: paths too long for one command line still drop the binary and keep 300 lines" "300|no" \
  "$(printf '%s\n' "$LONG_PUSH" | in_repo "$LONG" pre-push "$count_ranges" origin url 2>&1)"

seeded_repo
P="$REPO"
printf 'text\n' >"$P/b.dat"
git -C "$P" add b.dat
magic_blob="$(printf 'b\0in\n' | git -C "$P" hash-object -w --stdin)"
git -C "$P" update-index --add --cacheinfo "100644,$magic_blob,:(top)b.dat"
git -C "$P" update-index --add --cacheinfo "100644,$magic_blob,-b.dat"
expect "pre-commit: binaries named like pathspec magic or an option drop; the text file keeps its line" \
  $'b.dat\t1\t1' "$(in_repo "$P" pre-commit "$show_ranges" 2>&1)"
new_repo
T="$REPO"
printf 'text\n' >"$T/t.txt"
git -C "$T" add t.txt
expect "pre-commit: an unwritable ranges file fails the hook as a tool failure" \
  $'checks: awk exited 1 while listing the changed lines, so this change was not fully checked; fix that failure, then commit again\n|1' \
  "$(in_repo "$T" pre-commit 'mkdir "$CHECKS_TMP/dir"; checks_changed_lines "$CHECKS_TMP/dir" 2>&1 | grep "^checks:"; checks_finish 0; echo "|$?"')"

seeded_repo a.txt $'one\ntwo'
M="$REPO"
git -C "$M" checkout -q -b side
printf 'one\nside\nthree\n' >"$M/a.txt"
printf 'side file\n' >"$M/s.txt"
git -C "$M" add a.txt s.txt
git -C "$M" commit -q -m side
git -C "$M" checkout -q main
printf 'one\nmain\n' >"$M/a.txt"
git -C "$M" commit -q -am main
git -C "$M" merge -q --no-commit side >/dev/null 2>&1
printf 'one\nresolved\nthree\n' >"$M/a.txt"
git -C "$M" add a.txt
expect "pre-commit ranges in a merge: only the lines no parent holds" $'a.txt\t2\t2' \
  "$(in_repo "$M" pre-commit "$show_ranges")"
expect "worktree ranges in a merge: every line added against HEAD" $'a.txt\t2\t3\ns.txt\t1\t1' \
  "$(in_repo "$M" pre-commit "$show_ranges" --worktree)"

new_repo
G="$REPO"
printf 'seed\n' >"$G/seed.txt"
printf 'rename me\n' >"$G/r.txt"
printf '#!/bin/sh\n' >"$G/m.sh"
git -C "$G" add seed.txt r.txt m.sh
git -C "$G" commit -q -m seed
git -C "$G" checkout -q -b side
printf 'side\n' >"$G/s.txt"
printf 'inherited\n' >"$G/i.txt"
git -C "$G" mv r.txt rr.txt
chmod +x "$G/m.sh"
git -C "$G" add s.txt i.txt
git -C "$G" add --chmod=+x m.sh
git -C "$G" commit -q -m side
git -C "$G" checkout -q main
printf 'main\n' >"$G/main.txt"
git -C "$G" add main.txt
git -C "$G" commit -q -m main
git -C "$G" merge -q --no-commit side >/dev/null 2>&1
printf 'side\nresolved\n' >"$G/s.txt"
git -C "$G" add s.txt
expect "merge fixture: the merge is in progress, not fast-forwarded" yes \
  "$([[ -f "$G/.git/MERGE_HEAD" ]] && echo yes)"
expect "pre-commit files in a merge: only the paths that differ from every parent" 's.txt' \
  "$(in_repo "$G" pre-commit 'checks_files' | nul_list)"
expect "pre-commit files in a merge: nothing on stderr" "" \
  "$(in_repo "$G" pre-commit 'checks_files' 2>&1 >/dev/null)"
MERGE_ALL=$'i.txt\nm.sh\ns.txt'
MERGE_FALLBACK='failed while listing the paths this merge changes, so every staged path is checked'
merge_fallback() {
  local list
  list="$(in_repo "$G" pre-commit "$1; checks_files" 2>"$WORK/merge.err" | nul_list)"
  printf '%s|%s' "$list" "$(cat "$WORK/merge.err")"
}
expect "a failing git in a merge lists every staged path, with one line naming git" \
  "$MERGE_ALL|checks: git $MERGE_FALLBACK" \
  "$(merge_fallback 'git() { case " $* " in *" --no-renames "*) return 2 ;; esac; command git "$@"; }')"
expect "a failing sort in a merge lists every staged path, with one line naming sort" \
  "$MERGE_ALL|checks: sort $MERGE_FALLBACK" \
  "$(merge_fallback 'sort() { [[ "$1" == -z ]] && return 2; command sort "$@"; }')"
expect "a sort that exits 0 without sorting lists every staged path, with one line naming sort" \
  "$MERGE_ALL|checks: sort $MERGE_FALLBACK" \
  "$(merge_fallback 'sort() { cat "$2"; }')"
expect "a failing tool in a merge leaves the hook's exit status alone" "0" \
  "$(
    in_repo "$G" pre-commit 'sort() { return 2; }; checks_files >/dev/null; exit 0' 2>/dev/null
    echo $?
  )"
mkdir "$G/sub"
expect "pre-commit files in a merge: the same list from a subdirectory" 's.txt' \
  "$(in_repo "$G/sub" pre-commit 'checks_files' | nul_list)"
expect "worktree files in a merge: every path changed against HEAD" "$MERGE_ALL" \
  "$(in_repo "$G" pre-commit 'checks_files' --worktree | nul_list | sort)"
expect "a failing git in a merge with --include-exact-renames lists the exact rename too" $'i.txt\nm.sh\nrr.txt\ns.txt' \
  "$(in_repo "$G" pre-commit 'git() { case " $* " in *" --no-renames "*) return 2 ;; esac; command git "$@"; }; checks_files --include-exact-renames' 2>/dev/null | nul_list | sort)"
git -C "$G" commit -q --no-edit
expect "pre-commit files after the merge commits: nothing on stderr" "" \
  "$(in_repo "$G" pre-commit 'checks_files' 2>&1 >/dev/null)"

git -C "$G" checkout -q -b o1
printf 'o1\n' >"$G/o1.txt"
git -C "$G" add o1.txt
git -C "$G" commit -q -m o1
git -C "$G" checkout -q -b o2 main
printf 'o2\n' >"$G/o2.txt"
git -C "$G" add o2.txt
git -C "$G" commit -q -m o2
git -C "$G" checkout -q main
printf 'main again\n' >"$G/main.txt"
git -C "$G" commit -q -am main2
git -C "$G" merge -q --no-commit o1 o2 >/dev/null 2>&1
printf 'o2\nresolved\n' >"$G/o2.txt"
git -C "$G" add o2.txt
expect "octopus fixture: MERGE_HEAD names both heads" 2 \
  "$(grep -c . "$G/.git/MERGE_HEAD" 2>/dev/null)"
expect "pre-commit files in an octopus merge: only the path that differs from both heads" 'o2.txt' \
  "$(in_repo "$G" pre-commit 'checks_files' | nul_list)"

SHIMS="$WORK/shims"
mkdir "$SHIMS"
for t in awk git; do
  printf '#!/bin/sh\ncase " $* " in\n*"$SHIM_FAIL"*) echo "%s: fatal error: internal error" >&2; exit 2 ;;\nesac\nexec %s "$@"\n' \
    "$t" "$(command -v "$t")" >"$SHIMS/$t"
  chmod +x "$SHIMS/$t"
done
in_repo_failing() {
  local repo="$1" event="$2" marker="$3" snippet="$4" err rc
  shift 4
  err="$(PATH="$SHIMS:$PATH" SHIM_FAIL="$marker" in_repo "$repo" "$event" "$snippet" "$@" 2>&1 >/dev/null)"
  rc=$?
  printf '%s|%s' "$rc" "${err##*$'\n'}"
}
new_repo
F="$REPO"
printf 'one\ntwo\n' >"$F/a.txt"
git -C "$F" add a.txt
expect "a failing awk in checks_changed_lines fails the hook" \
  "$(tool_failed awk 'listing the changed lines')" \
  "$(in_repo_failing "$F" pre-commit changed-ranges.awk 'checks_changed_lines; exit 0')"
expect "a failing git diff in checks_changed_lines fails the hook" \
  "$(tool_failed git 'listing the changed lines')" \
  "$(in_repo_failing "$F" pre-commit '-U0' 'checks_changed_lines; exit 0')"
expect "a failing awk in checks_filter_findings fails the hook" \
  "$(tool_failed awk 'filtering the findings to the changed lines')" \
  "$(in_repo_failing "$F" pre-commit 'getline l < ranges' 'checks_changed_lines; printf "a.txt:1: x\n" | checks_filter_findings >/dev/null; exit 0')"
expect "checks_filter_findings with no ranges file fails the hook" \
  "$(tool_failed awk 'filtering the findings to the changed lines')" \
  "$(in_repo_failing "$F" pre-commit 'no-such-marker' 'printf "a.txt:1: x\n" | checks_filter_findings >/dev/null; exit 0')"
expect "a failing tool also makes the function return non-zero" "1" \
  "$(PATH="$SHIMS:$PATH" SHIM_FAIL=changed-ranges.awk in_repo "$F" pre-commit 'checks_changed_lines; echo $?' 2>/dev/null)"
expect "a failing tool keeps a hook's own non-zero exit" "3" \
  "$(
    PATH="$SHIMS:$PATH" SHIM_FAIL=changed-ranges.awk in_repo "$F" pre-commit 'checks_changed_lines; exit 3' 2>/dev/null
    echo $?
  )"
expect "tools that all succeed pass through the shims unchanged" $'a.txt:1: x\n0' \
  "$(
    PATH="$SHIMS:$PATH" SHIM_FAIL='no-such-marker' in_repo "$F" pre-commit 'checks_changed_lines; printf "a.txt:1: x\nb:1: y\n" | checks_filter_findings' 2>/dev/null
    echo $?
  )"
expect "a failing awk narrowing a merge to its own lines fails the hook" \
  "$(tool_failed awk 'listing the lines the merge adds')" \
  "$(in_repo_failing "$M" pre-commit 'NR == FNR' 'checks_changed_lines; exit 0')"
expect "a failing git cat-file in the binary test fails the hook" \
  "$(tool_failed git 'testing the changed files for binary content')" \
  "$(in_repo_failing "$F" pre-commit 'cat-file --batch' 'checks_changed_lines; exit 0')"
expect "a failing awk in the binary test fails the hook" \
  "$(tool_failed awk 'testing the changed files for binary content')" \
  "$(in_repo_failing "$F" pre-commit nul-blob-paths.awk 'checks_changed_lines; exit 0')"

ARGV_SHIMS="$WORK/argv-shims"
mkdir "$ARGV_SHIMS"
printf '#!/bin/sh\nn=0\nfor a in "$@"; do\n  case "$a" in *.txt) n=$((n + 1)) ;; esac\ndone\nif [ "$n" -gt 2 ]; then echo "git: $n paths on argv" >&2; exit 2; fi\nexec %s "$@"\n' \
  "$(command -v git)" >"$ARGV_SHIMS/git"
chmod +x "$ARGV_SHIMS/git"
seeded_repo outside.txt old
S="$REPO"
set_paths=(-lead.txt "a b.txt" r1.txt r2.txt same.txt)
rewrote=(-lead.txt "a b.txt" r1.txt r2.txt)
lf_name=$'lf\nname.txt'
if printf 'x\n' >"$S/$lf_name" 2>/dev/null; then
  set_paths+=("$lf_name")
  rewrote=(-lead.txt "a b.txt" "$lf_name" r1.txt r2.txt)
fi
for f in "${set_paths[@]}"; do
  printf 'x\n' >"$S/$f"
done
git -C "$S" add -- "${set_paths[@]}"
for f in "${rewrote[@]}"; do
  printf 'formatted\n' >"$S/$f"
done
printf 'unstaged edit\n' >"$S/outside.txt"
expect "the argv stub refuses a long path list" 2 \
  "$(
    PATH="$ARGV_SHIMS:$PATH" git -C "$S" add -- "${rewrote[@]}" 2>/dev/null
    echo $?
  )"
expect "restage: prints the rewritten paths, none on argv" "$(printf '%s\n' "${rewrote[@]}")"$'\n|0' \
  "$(PATH="$ARGV_SHIMS:$PATH" in_repo "$S" pre-commit 'checks_restage "$@"; echo "|$?"' "${set_paths[@]}")"
expect "restage: stages the rewritten paths and leaves other unstaged edits" 'outside.txt' \
  "$(git -C "$S" diff --name-only -z | nul_list)"
expect "restage: the index holds the rewrite" 'formatted' "$(git -C "$S" show ':-lead.txt')"
expect "restage: nothing rewritten prints and stages nothing" '|0' \
  "$(in_repo "$S" pre-commit 'checks_restage same.txt; echo "|$?"')"
printf 'again\n' >"$S/r1.txt"
expect "a failing git add in checks_restage fails the hook" \
  "$(tool_failed git 'staging the rewritten files')" \
  "$(in_repo_failing "$S" pre-commit 'pathspec-file-nul' 'checks_restage r1.txt; exit 0')"
expect "a failing git diff in checks_restage fails the hook" \
  "$(tool_failed git 'listing the rewritten files')" \
  "$(in_repo_failing "$S" pre-commit 'ignore-submodules=all' 'checks_restage r1.txt; exit 0')"

new_repo
H="$REPO"
cat >"$H/.git/hooks/pre-commit" <<EOF
#!/usr/bin/env bash
lib='$LIB'
. '$LIB'
checks_init pre-commit "\$@" || exit 0
checks_require_tool nosuchtool-xyz "cargo install nosuchtool-xyz"
echo "ran past the tool check" >&2
exit 0
EOF
chmod +x "$H/.git/hooks/pre-commit"
printf 'x\n' >"$H/x.txt"
git -C "$H" add x.txt

out="$(CLAUDECODE=1 git -C "$H" commit -q -m one 2>&1)"
rc=$?
expect "agent: a missing tool fails the commit" 1 "$rc"
expect "agent: the failure names the install command and the skip key" \
  $'FAIL: nosuchtool-xyz missing. Install: cargo install nosuchtool-xyz\nNot run: this check. Not a fix: bypassing the hook.\nTo skip only while nosuchtool-xyz is missing: git -c checks.skipmissing=nosuchtool-xyz commit ...' \
  "$out"

out="$(AI_AGENT=codex git -C "$H" commit -q -m one 2>&1)"
expect "agent: AI_AGENT also marks an agent" 1 "$?"

out="$(CLAUDECODE=1 git -C "$H" -c checks.skipmissing='other, nosuchtool-xyz' commit -q -m one 2>&1)"
rc=$?
expect "skip-propagation: git -c checks.skipmissing reaches the hook and skips" "0 SKIPPED: nosuchtool-xyz (missing)" "$rc $out"

out="$(CLAUDECODE=1 git -C "$H" -c checks.skipmissing=nosuchtool commit -q -m two --allow-empty 2>&1)"
expect "skip-propagation: the key matches whole names only" 1 "$?"

out="$(git -C "$H" commit -q -m three --allow-empty 2>&1)"
rc=$?
expect "human: a missing tool is a one-line notice and the commit goes through" \
  "0 NOTICE: nosuchtool-xyz missing, so this check did not run. Install: cargo install nosuchtool-xyz" "$rc $out"

expect "set -e: an unset skip key does not abort a sourcing script" "not listed" \
  "$(cd "$H" && bash -e -c "lib='$LIB'; . '$LIB'; checks_skip_listed typos || echo 'not listed'")"
expect "set -e: a present tool passes under errexit" "present" \
  "$(cd "$H" && bash -e -c "lib='$LIB'; . '$LIB'; checks_init pre-commit; checks_require_tool git x; echo present")"

REMOTE="$WORK/remote.git"
git init -q --bare -b main "$REMOTE"
new_repo
P="$REPO"
seed_topic "$REMOTE"
zero=0000000000000000000000000000000000000000

expect "pre-push: an existing remote branch ranges from the remote sha" "$base_sha $topic_sha" \
  "$(push_ref topic "$topic_sha" "$base_sha" | in_repo "$P" pre-push 'cat "$CHECKS_TMP/push-ranges"' origin url)"
expect "pre-push: a deletion is skipped" "" \
  "$(printf '(delete) %s refs/heads/old %s\n' "$zero" "$base_sha" | in_repo "$P" pre-push 'cat "$CHECKS_TMP/push-ranges"' origin url)"

git -C "$P" remote set-head origin main >/dev/null
expect "pre-push: a new branch starts at its merge-base with <remote>/HEAD" "$base_sha $topic_sha" \
  "$(push_ref topic "$topic_sha" "$zero" | in_repo "$P" pre-push 'cat "$CHECKS_TMP/push-ranges"' origin url)"
expect "pre-push: the range's changed lines" $'f.txt\t2\t2' \
  "$(push_ref topic "$topic_sha" "$zero" | in_repo "$P" pre-push "$show_ranges" origin url)"
unfetched=1234567890abcdef1234567890abcdef12345678
out="$(push_ref topic "$topic_sha" "$unfetched" | in_repo "$P" pre-push 'checks_changed_lines; echo "rc=$?"; cat "$CHECKS_TMP/push-ranges" "$CHECKS_TMP/ranges"' origin url 2>&1)"
expect "pre-push: an unfetched remote sha ranges from the merge-base, with a notice" \
  "NOTICE: $unfetched is not in this clone, so refs/heads/topic is checked from its merge-base with the default branch; fetch to check against the remote."$'\n'"rc=0"$'\n'"$base_sha $topic_sha"$'\n'$'f.txt\t2\t2' "$out"
printf 'pushed\0bin\n' >"$P/p.dat"
git -C "$P" add p.dat
git -C "$P" commit -q -m bin
bin_sha="$(git -C "$P" rev-parse HEAD)"
git -C "$P" rm -q --cached p.dat
expect "pre-push ranges: a binary file in the pushed commit is dropped" $'f.txt\t2\t2' \
  "$(push_ref topic "$bin_sha" "$zero" | in_repo "$P" pre-push "$show_ranges" origin url)"
git -C "$P" reset -q --hard "$topic_sha"
rm -f "$P/p.dat"
git -C "$P" switch -q -c tip1 "$base_sha"
printf 'one\n' >"$P/one.txt"
printf 'text here\n' >"$P/shared.dat"
git -C "$P" add one.txt shared.dat
git -C "$P" commit -q -m tip1
tip1_sha="$(git -C "$P" rev-parse HEAD)"
git -C "$P" switch -q -c tip2 "$base_sha"
printf 'two\n' >"$P/two.txt"
printf 'tw\0o\n' >"$P/two.dat"
printf 'bin\0here\n' >"$P/shared.dat"
git -C "$P" add two.txt two.dat shared.dat
git -C "$P" commit -q -m tip2
tip2_sha="$(git -C "$P" rev-parse HEAD)"
expect "pre-push ranges: each pushed tip's bytes decide" $'one.txt\t1\t1\ntwo.txt\t1\t1' \
  "$({ push_ref tip1 "$tip1_sha" "$base_sha" && push_ref tip2 "$tip2_sha" "$base_sha"; } |
    in_repo "$P" pre-push 'checks_changed_lines; LC_ALL=C sort "$CHECKS_TMP/ranges"' origin url)"
git -C "$P" switch -q topic

git -C "$P" remote set-head origin -d >/dev/null
expect "pre-push: without <remote>/HEAD, ls-remote --symref finds the default branch" "$base_sha $topic_sha" \
  "$(push_ref topic "$topic_sha" "$zero" | in_repo "$P" pre-push 'cat "$CHECKS_TMP/push-ranges"' origin url)"

git -C "$P" remote add nowhere "$WORK/missing.git"
out="$(push_ref topic "$topic_sha" "$zero" | in_repo "$P" pre-push 'cat "$CHECKS_TMP/push-ranges"; echo "rc=$?"' nowhere url 2>&1)"
expect "pre-push: with no default branch the whole ref is checked" "4b825dc642cb6eb9a060e54bf8d69288fbee4904 $topic_sha"$'\nrc=0' "$out"

git -C "$P" branch -q -u origin/main
expect "pre-push: no stdin ranges the branch against its upstream" "$base_sha $topic_sha" \
  "$(in_repo "$P" pre-push 'cat "$CHECKS_TMP/push-ranges"' origin url </dev/null)"

REMOTE256="$WORK/remote256.git"
if git init -q --bare --object-format=sha256 -b main "$REMOTE256" 2>/dev/null; then
  new_repo --object-format=sha256
  S="$REPO"
  seed_topic "$REMOTE256"
  git -C "$S" remote set-head origin main >/dev/null
  zero256="$(printf '0%.0s' {1..64})"
  expect "pre-push sha256: a new branch starts at its merge-base" "$base_sha $topic_sha" \
    "$(push_ref topic "$topic_sha" "$zero256" | in_repo "$S" pre-push 'cat "$CHECKS_TMP/push-ranges"' origin url)"
  expect "pre-push sha256: a deletion is skipped" "" \
    "$(printf '(delete) %s refs/heads/old %s\n' "$zero256" "$base_sha" | in_repo "$S" pre-push 'cat "$CHECKS_TMP/push-ranges"' origin url)"
else
  echo "skip: this git cannot create a SHA-256 repository"
fi

new_repo
Q="$REPO"
printf 'one\ntwo\n' >"$Q/f.txt"
printf 'gone\n' >"$Q/del.txt"
git -C "$Q" add f.txt del.txt
git -C "$Q" commit -q -m base
qbase="$(git -C "$Q" rev-parse HEAD)"
git -C "$Q" switch -q -c one
printf 'one\ncommitted\n' >"$Q/f.txt"
printf 'only one\n' >"$Q/g.txt"
git -C "$Q" rm -q del.txt
ln -s f.txt "$Q/link"
git -C "$Q" add f.txt g.txt link
git -C "$Q" commit -q -m one
qone="$(git -C "$Q" rev-parse HEAD)"
git -C "$Q" switch -q -c two "$qbase"
printf 'one\nother ref\n' >"$Q/f.txt"
printf 'only two\n' >"$Q/h.txt"
git -C "$Q" add h.txt
git -C "$Q" commit -q -am two
qtwo="$(git -C "$Q" rev-parse HEAD)"
git -C "$Q" checkout -q one
printf 'worktree edit\nthat shifts lines\n' >"$Q/f.txt"
push_one="$(push_ref one "$qone" "$qbase")"
push_two="$push_one"$'\n'"$(push_ref two "$qtwo" "$qbase")"
expect "pre-push reader: the committed content, not the edited worktree" $'one\ncommitted' \
  "$(printf '%s\n' "$push_one" | in_repo "$Q" pre-push 'checks_file_text f.txt' origin url)"
expect "pre-push reader: with two refs, each path comes from its own tip" "only one|only two" \
  "$(printf '%s\n' "$push_two" | in_repo "$Q" pre-push 'printf "%s|%s" "$(checks_file_text g.txt)" "$(checks_file_text h.txt)"' origin url)"
expect "pre-push reader: --tip picks the tip when two refs change one path" $'one\ncommitted|one\nother ref' \
  "$(printf '%s\n' "$push_two" | in_repo "$Q" pre-push 'printf "%s|%s" "$(checks_file_text --tip "$3" f.txt)" "$(checks_file_text --tip "$4" f.txt)"' origin url "$qone" "$qtwo")"
expect "pre-push reader: a path deleted at the tip is not a regular file" no \
  "$(printf '%s\n' "$push_one" | in_repo "$Q" pre-push 'checks_regular_file del.txt && echo yes || echo no' origin url)"
expect "pre-push reader: a path deleted at the tip returns non-zero and no content" "|1" \
  "$(printf '%s\n' "$push_one" | in_repo "$Q" pre-push 'checks_file_text del.txt; echo "|$?"' origin url)"
expect "pre-push reader: a symlink at the tip is not a regular file" no \
  "$(printf '%s\n' "$push_one" | in_repo "$Q" pre-push 'checks_regular_file link && echo yes || echo no' origin url)"
expect "pre-push: a failing git diff on an earlier pushed range fails the hook" \
  "$(tool_failed git 'listing the changed lines' push)" \
  "$(printf '%s\n' "$push_two" | in_repo_failing "$Q" pre-push "$qone --no-color --no-ext-diff --no-textconv -U0" 'checks_changed_lines; exit 0' origin url)"
expect "pre-push reader: a path no pushed range touches is not readable" "|1" \
  "$(printf '%s\n' "$push_one" | in_repo "$Q" pre-push 'checks_file_text h.txt; echo "|$?"' origin url)"
expect "pre-push reader: a <rev> argument reads that commit, as --tip does" $'one\nother ref' \
  "$(printf '%s\n' "$push_two" | in_repo "$Q" pre-push 'checks_file_text f.txt "$3"' origin url "$qtwo")"
expect "worktree reader: reads the file on disk" $'worktree edit\nthat shifts lines' \
  "$(in_repo "$Q" pre-commit 'checks_file_text f.txt' --worktree)"
expect "worktree reader: a symlink is not a regular file" no \
  "$(in_repo "$Q" pre-commit 'checks_regular_file link && echo yes || echo no' --worktree)"
expect "pre-commit reader: reads the index, not the unstaged edit" $'one\ncommitted' \
  "$(in_repo "$Q" pre-commit 'checks_file_text f.txt')"
expect "pre-commit reader: a symlink in the index is not a regular file" no \
  "$(in_repo "$Q" pre-commit 'checks_regular_file link && echo yes || echo no')"

no_tmp="$WORK/no-such-tmp"
expect "an unwritable temp root fails init and says the check did not run" \
  "checks: could not create a temp directory under $no_tmp, so this check did not run; make it writable or set TMPDIR to a writable directory, then commit again"$'\n|9' \
  "$(
    TMPDIR="$no_tmp" in_repo "$Q" pre-commit 'exit 0' 2>&1 >/dev/null | grep '^checks:'
    echo "|${PIPESTATUS[0]}"
  )"

lint_32() {
  grep -nE '^[^#]*(declare -A|local -A|mapfile|readarray|\$\{[A-Za-z_]+(,,|\^\^)|;;&|\|&|&>>|\[\[ -v |local -n|declare -n|coproc|wait -n|\$\{[A-Za-z_]+\[-1\]\})' "$1"
}
for f in "$LIB" "$HERE/standards-check-lib.sh" "$HERE/missing-tool.sh" "$HERE/../../plugins/spelling/git-hooks/lint.sh" "$HERE/../../plugins/spelling/git-hooks/adapters.sh"; do
  [[ -f "$f" ]] || continue
  hits="$(lint_32 "$f")"
  expect "bash 3.2 syntax: $(basename "$f") uses nothing newer" "" "$hits"
done
expect "bash 3.2 lint catches what it guards" yes \
  "$(printf 'declare -A m=()\n' >"$WORK/bad.sh" && lint_32 "$WORK/bad.sh" >/dev/null && echo yes)"
expect "function names are POSIX-safe (no ::)" "" "$(grep -hnE '^[a-z_]+::' "$LIB" "$HERE/standards-check-lib.sh" "$HERE/missing-tool.sh")"

mkdir -p "$WORK/bypass/bash-format" "$WORK/bypass/guardrails"
bypass_hook() {
  cat >"$WORK/bypass/$1.sh" <<EOF
#!/bin/sh
lib="$LIB"
. "\$lib" || exit 1
checks_init $2 "\$@" || exit 0
echo ran-$3
exit 1
EOF
  chmod +x "$WORK/bypass/$1.sh"
}
bypass_hook bash-format/format pre-commit formatter
bypass_hook guardrails/pre-commit-content pre-commit guardrails-pre-commit
bypass_hook guardrails/pre-push-content pre-push guardrails-pre-push
run_bypass() {
  local hook="$1" out
  shift
  out="$(cd "$Q" && sh "$WORK/bypass/$hook.sh" "$@" 2>&1)"
  printf '%s|%s' "$?" "$out"
}
expect "SKIP_PLUGIN_GIT_HOOKS=1: skips formatter via check-lib with stderr report and exit 0" \
  "0|SKIPPED: bash-format-format (SKIP_PLUGIN_GIT_HOOKS=1)" "$(SKIP_PLUGIN_GIT_HOOKS=1 run_bypass bash-format/format)"
expect "SKIP_PLUGIN_GIT_HOOKS=all: skips formatter via check-lib with stderr report and exit 0" \
  "0|SKIPPED: bash-format-format (SKIP_PLUGIN_GIT_HOOKS=all)" "$(SKIP_PLUGIN_GIT_HOOKS=all run_bypass bash-format/format)"
expect "SKIP_PLUGIN_GIT_HOOKS=<plugin>-<entry>: skips named formatter via check-lib" \
  "0|SKIPPED: bash-format-format (SKIP_PLUGIN_GIT_HOOKS=bash-format-format)" \
  "$(SKIP_PLUGIN_GIT_HOOKS=bash-format-format run_bypass bash-format/format)"
expect "SKIP_PLUGIN_GIT_HOOKS=<list>: skips formatter when base name matches" \
  "0|SKIPPED: bash-format-format (SKIP_PLUGIN_GIT_HOOKS=other,format)" \
  "$(SKIP_PLUGIN_GIT_HOOKS=other,format run_bypass bash-format/format)"
expect "SKIP_PLUGIN_GIT_HOOKS=<other>: runs formatter normally when name does not match" "1|ran-formatter" \
  "$(SKIP_PLUGIN_GIT_HOOKS=other-check run_bypass bash-format/format)"
expect "CHECKS_NO_BYPASS=1: SKIP_PLUGIN_GIT_HOOKS skips nothing" "1|ran-formatter" \
  "$(SKIP_PLUGIN_GIT_HOOKS=1 CHECKS_NO_BYPASS=1 run_bypass bash-format/format)"
expect "--resolve: SKIP_PLUGIN_GIT_HOOKS skips nothing" "1|ran-formatter" \
  "$(SKIP_PLUGIN_GIT_HOOKS=1 run_bypass bash-format/format --resolve)"
expect "SKIP_PLUGIN_GIT_HOOKS unset: runs formatter normally" "1|ran-formatter" "$(run_bypass bash-format/format)"
for skip_val in 1 all guardrails-pre-commit-content pre-commit-content; do
  expect "SKIP_PLUGIN_GIT_HOOKS=$skip_val: never skips guardrails pre-commit-content" "1|ran-guardrails-pre-commit" \
    "$(SKIP_PLUGIN_GIT_HOOKS="$skip_val" run_bypass guardrails/pre-commit-content)"
done
for skip_val in 1 all guardrails-pre-push-content pre-push-content; do
  expect "SKIP_PLUGIN_GIT_HOOKS=$skip_val: never skips guardrails pre-push-content" "1|ran-guardrails-pre-push" \
    "$(SKIP_PLUGIN_GIT_HOOKS="$skip_val" run_bypass guardrails/pre-push-content </dev/null)"
done

echo "check-lib: $PASS passed, $FAIL failed"
((FAIL == 0))
