#!/usr/bin/env bash

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
RDT_AB=""
trap 'rm -rf "$TEST_TMPDIR" "$RDT_AB"' EXIT
# shellcheck source=block-root-delete-target-fixtures.sh
source "$HOOK_DIR/block-root-delete-target-fixtures.sh"

rdt_allowed_roots_fixture
RDT_G="$RDT_AB/own"
mkdir -p "$RDT_G/repo"
rdt_git() { git -C "$1" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false -c core.hooksPath=/dev/null "${@:2}"; }
rdt_repo() {
  git init -q "$1" && printf 'node_modules/\nbuild/\n' >"$1/.gitignore" && mkdir -p "$1/src" "$1/lib" &&
    echo a >"$1/src/a" && echo b >"$1/lib/b" && rdt_git "$1" add -A && rdt_git "$1" commit -q -m init
}
if ! rdt_repo "$RDT_G/repo" || ! rdt_repo "$RDT_G/foreign"; then
  echo "FAIL: the repositories of this test could not be created"
  exit 1
fi
for rdt_n in other locked dirty; do rdt_git "$RDT_G/repo" worktree add -q "$RDT_G/$rdt_n" -b "$rdt_n" || exit 1; done
rdt_git "$RDT_G/repo" worktree lock "$RDT_G/locked"
for rdt_n in repo other locked dirty foreign; do
  mkdir -p "$RDT_G/$rdt_n/node_modules/x" "$RDT_G/$rdt_n/build"
  echo x >"$RDT_G/$rdt_n/build/o"
done
RDT_O="$RDT_G/other"
RDT_D="$RDT_G/dirty"
echo c >>"$RDT_D/src/a"
mkdir -p "$RDT_D/new" "$RDT_D/staged"
echo n >"$RDT_D/new/n"
echo s >"$RDT_D/staged/s"
rdt_git "$RDT_D" add staged
rdt_git "$RDT_D" update-index --assume-unchanged lib/b
echo c >>"$RDT_D/lib/b"
mkdir -p "$RDT_O/build/trees"
rdt_git "$RDT_G/repo" worktree add -q "$RDT_O/build/trees/inner" -b inner || exit 1
mkdir -p "$RDT_O/build/clone/.git" "$RDT_O/build/clone/docs" "$RDT_G/plain"

rdt_own() {
  expect_both "own worktree: $1" "$2" --cwd "${4:-$RDT_G/repo}" --command "$3" -- "HOME=$RDT_AH" "${@:5}"
}
rdt_own 'an ignored folder after a cd allowed' 0 'cd ../other && rm -rf node_modules'
rdt_own 'an ignored folder by relative path allowed' 0 'rm -rf ../other/node_modules'
rdt_own 'an ignored folder by absolute path allowed' 0 "rm -rf '$RDT_O/node_modules'"
rdt_own 'the contents of an ignored folder allowed' 0 'rm -rf ../other/node_modules/*'
rdt_own 'an unchanged tracked folder allowed' 0 'rm -rf ../other/src'
rdt_own 'a path that does not exist allowed' 0 'rm -rf ../other/nothing'
rdt_own 'errors sent to /dev/null allowed' 0 'cd ../other && rm -rf node_modules 2>/dev/null'
rdt_own 'all output sent to /dev/null allowed' 0 'cd ../other && rm -rf node_modules >/dev/null 2>&1'
rdt_own 'both streams sent to /dev/null allowed' 0 'cd ../other >/dev/null; rm -rf node_modules &>/dev/null; cd ..'
rdt_own 'an ignored folder beside changes allowed' 0 'rm -rf ../dirty/node_modules'
rdt_own 'the main worktree from a linked one, an ignored folder allowed' 0 'rm -rf ../repo/build' "$RDT_O"

while IFS='|' read -r rdt_name rdt_cmd; do
  rdt_own "$rdt_name allowed" 0 "$rdt_cmd"
done <<'EOF'
a write before the delete|echo x > ../other/node_modules/new && rm -rf ../other/node_modules
a write after the delete|rm -rf ../other/node_modules && echo x > ../other/node_modules/new
a bare redirect after the delete|rm -rf ../other/node_modules && > ../other/node_modules/new
a bare redirect before the delete|> ../other/src/a; rm -rf ../other/src
a bare append before the delete|>> ../other/src/a; rm -rf ../other/src
a bare read-write redirect before the delete|<> ../other/src/a; rm -rf ../other/src
a bare redirect with a descriptor|3>../other/src/a; rm -rf ../other/src
a bare redirect inside a group|{ > ../other/src/a; }; rm -rf ../other/src
a redirect to a name that starts with /dev/null|rm -rf ../other/src >/dev/null/../../x
a tool before the delete|touch ../other/node_modules/x && rm -rf ../other/node_modules
a tool after the delete|cd ../other && rm -rf node_modules && npm install
a substitution beside the delete|rm -rf ../other/node_modules "$(touch ../other/node_modules/x)"
work of its own in a scratch folder|cd ../other; mkdir -p build/a; cp src/a build/a; echo built > build/a/out; rm -rf build/a; git status --short
a new folder moved in after the delete|cd ../other && rm -rf build/o && mv src/new build/o
a commit message naming remove after the delete|rm -rf ../other/node_modules && git commit -m "remove stale build"
a docker rm after the delete|rm -rf ../other/node_modules && docker rm stale-box
xargs with separate -n 1 option|find ../other/build -type f -print0 | xargs -0 -n 1 rm -f
EOF

while IFS='|' read -r rdt_name rdt_cmd; do
  rdt_own "$rdt_name blocks" 2 "$rdt_cmd"
done <<'EOF'
the worktree itself|rm -rf ../other
the worktree itself with a slash|rm -rf ../other/
the worktree itself after a cd|cd ../other && rm -rf .
everything in the worktree|rm -rf ../other/*
its .git file|rm -rf ../other/.git
the folder of all worktrees|rm -rf ..
a modified tracked file|rm -rf ../dirty/src
an untracked file|rm -rf ../dirty/new
a staged file|rm -rf ../dirty/staged
a change hidden by assume-unchanged|rm -rf ../dirty/lib
a locked worktree|rm -rf ../locked/node_modules
a locked worktree after a cd|cd ../locked && rm -rf node_modules
one clean and one locked worktree|rm -rf ../other/build/o ../locked/build
a worktree of another repository|rm -rf ../foreign/build
a folder that is no worktree|rm -rf ../plain/x
a clone inside the worktree|rm -rf ../other/build/clone
a path in a clone inside the worktree|rm -rf ../other/build/clone/docs
an ignored folder that holds a registered worktree|rm -rf ../other/build/trees
a parent of a folder that holds a registered worktree|rm -rf ../other/build
a glob over changed files|rm -rf ../dirty/n*
a glob over changed files after a cd|cd ../dirty && rm -rf s*
a glob for the folder of a changed file|rm -rf ../dirty/*/n
a brace list with one changed folder|rm -rf ../dirty/{node_modules,src}
one clean and one changed folder|rm -rf ../dirty/node_modules ../dirty/new
a changed folder in another letter case|rm -rf ../dirty/SRC
an untracked folder in another letter case|rm -rf ../dirty/NEW
a change hidden by assume-unchanged in another letter case|rm -rf ../dirty/LIB
a Windows short name|rm -rf ../other/NODE_M~1
a name outside ASCII|rm -rf ../other/büild
a file moved in before the delete|mv src/a ../other/build/ && rm -rf ../other/build/o
a file moved in before shred|mv src/a ../other/build/o && shred -u ../other/build/o
a file moved in before truncate|mv src/a ../other/build/o && truncate -s 0 ../other/build/o
a file moved in before dd|mv src/a ../other/build/o && dd if=/dev/null of=../other/build/o
a file moved in before python shutil.rmtree|mv src/a ../other/build/o; python3 -c "import shutil; shutil.rmtree('../other/build/o')"
a file moved in before node fs.rmSync|mv src/a ../other/build/o; node -e "require('fs').rmSync('../other/build/o',{recursive:true})"
a python move and rmtree after a clean rm|rm -rf ../other/build/o; python3 -c "import shutil; shutil.move('src/a','../other/build/o'); shutil.rmtree('../other/build/o')"
a versioned python move and rmtree after a clean rm|rm -rf ../other/build/o; python3.12 -c "import shutil; shutil.move('src/a','../other/build/o'); shutil.rmtree('../other/build/o')"
a nodejs move and rmSync after a clean rm|rm -rf ../other/build/o; nodejs -e "require('fs').renameSync('src/a','../other/build/o'); require('fs').rmSync('../other/build/o',{recursive:true})"
a quoted python move and rmtree after a clean rm|rm -rf ../other/build/o; "python3" -c "import shutil; shutil.move('src/a','../other/build/o'); shutil.rmtree('../other/build/o')"
a file moved in by python shutil.move|python3 -c "import shutil; shutil.move('src/a','../other/build/o')"; rm -rf ../other/build/o
a file moved in by python Path.rename|python -c 'from pathlib import Path; Path("src/a").rename("../other/build/o")'; rm -rf ../other/build/o
an uninspected script before the delete|cd ../other; mkdir -p build/a; node build.mjs; rm -rf build/a
a file moved in inside a command substitution|rm -rf ../other/node_modules "$(mv src/a ../other/node_modules/x)"
a file moved in inside a redirection target substitution|rm -rf ../other/build/o >"$(mv src/a ../other/build/o/x; echo /dev/null)"
a file moved in by tar --remove-files|tar --remove-files -cf /tmp/a.tar src/a && rm -rf ../other/build/o
a file moved in by quoted mv|"mv" src/a ../other/build/o && rm -rf ../other/build/o
a file moved into a folder that a variable names|d=../other/build/o; mv src/a $d; rm -rf $d
a file moved in inside a loop|for i in 1 2; do rm -rf ../other/build/o; mv src/a$i ../other/build/o; done
a file moved in inside a C-style for loop|for((i=0;i<2;i++)); do rm -rf ../other/build/o; mv src/a ../other/build/o; done
a file moved in inside a while loop|while true; do rm -rf ../other/build/o; mv src/a ../other/build/o; break; done
a file moved in by find -exec inside a while loop|while true; do rm -rf ../other/build/o; find src -name a -exec mv {} ../other/build/o \; ; break; done
a file moved in by xargs inside a while loop|while true; do rm -rf ../other/build/o; echo src/a | xargs -I{} mv {} ../other/build/o; break; done
a file moved in before calling a spaced-paren function|f ( ) { rm -rf ../other/build/o; }; mv src/a ../other/build/o; f
a GIT_EXTERNAL_DIFF program before the delete|GIT_EXTERNAL_DIFF=./mv.sh git diff; rm -rf ../other/build/o
a git diff --ext-diff helper before the delete|git diff --no-index --ext-diff a b; rm -rf ../other/build/o
an LD_PRELOAD library before the delete|LD_PRELOAD=./mv.so ls; rm -rf ../other/build/o
a file moved in by find with quoted -exec|find src -type f '-exec' mv {} ../other/build/o \; ; rm -rf ../other/build/o
a file moved in and deleted by xargs sh -c|find src -name a | xargs -I{} sh -c 'mv {} ../other/build/o; rm -rf ../other/build/o'
a file moved in and deleted by parallel sh -c|find src -name a | parallel sh -c 'mv {} ../other/build/o; rm -rf ../other/build/o'
stashed changes brought back before the delete|cd ../other && git stash pop && rm -rf src
a move by git before the delete|cd ../other && git -C . mv src/a lib/a && rm -rf lib
a link before the delete|ln -s src/a ../other/build/o && rm -rf ../other/build/o/
a symlink-preserving cp before the delete|cp -a src/a ../other/later && rm -rf ../other/later/sub
a backup-producing cp before deleting the backup|cp --backup=simple --suffix=.bak src/a ../other/important; rm -rf ../other/important.bak
an abbreviated --backu cp before deleting the backup|cp --backu=simple src/a ../other/important; rm -rf ../other/important~
an abbreviated --arch cp before the delete|cp --arch src/a ../other/later && rm -rf ../other/later/sub
a sort --compress-program helper before the delete|sort --compress-program=./mv.sh src/a; rm -rf ../other/build/o
a background delete racing with a later mv|{ cat /tmp/gate; rm -rf ../other/build/o; } & mv src/a ../other/build/o/; wait
a piped delete racing with a later mv|{ cat /tmp/gate; rm -rf ../other/build/o; } | mv src/a ../other/build/o/
a coproc delete racing with a later mv|coproc { cat /tmp/gate; rm -rf ../other/build/o; }; mv src/a ../other/build/o/
a short-flag backup cp before deleting the backup|cp -b src/a ../other/important; rm -rf ../other/important~
a setsid rm after a clean rm and mv|rm -rf ../other/build/o; mv src/a ../other/build/o; setsid rm -rf ../other/build/o
an ionice rm after a clean rm and mv|rm -rf ../other/build/o; mv src/a ../other/build/o; ionice -c 3 rm -rf ../other/build/o
a systemd-run rm after a clean rm and mv|rm -rf ../other/build/o; mv src/a ../other/build/o; systemd-run rm -rf ../other/build/o
a stdbuf rm after a clean rm and mv|rm -rf ../other/build/o; mv src/a ../other/build/o; stdbuf -o0 rm -rf ../other/build/o
a busybox rm after a clean rm and mv|rm -rf ../other/build/o; mv src/a ../other/build/o; busybox rm -rf ../other/build/o
an npm exec rm after a clean rm and mv|rm -rf ../other/build/o; mv src/a ../other/build/o; npm exec -- rm -rf ../other/build/o
a docker run rm after a clean rm and mv|rm -rf ../other/build/o; mv src/a ../other/build/o; docker run --rm alpine rm -rf ../other/build/o
a git fetch --upload-pack rm after a clean rm and mv|rm -rf ../other/build/o; mv src/a ../other/build/o; git fetch --upload-pack='rm -rf ../other/build/o' .
a git push --exec rm after a clean rm and mv|rm -rf ../other/build/o; mv src/a ../other/build/o; git push --exec='rm -rf ../other/build/o' .
a delete through sudo|sudo rm -rf ../other/node_modules
a glob with no match before the last part|rm -rf ../other/no*such/x
a dotdot out of the worktree|rm -rf ../other/build/../../foreign/build
a forced worktree remove|git worktree remove --force ../other
a forced worktree remove by name|git worktree remove -f other
a forced remove of a changed worktree|git worktree remove --force ../dirty
a write before a forced remove|touch ../other/x && git worktree remove --force ../other
EOF
rdt_own 'the main worktree itself from a linked one blocks' 2 'rm -rf ../repo' "$RDT_O"
rdt_own 'a plain comment line before the delete allowed' 0 $'# drop cache\nrm -rf ../other/node_modules'
rdt_own 'a file moved between comments with apostrophes blocks' 2 $'mkdir -p ../other/build # don\'t fail\nmv src/a ../other/build/o # it\'s new\nrm -rf ../other/build/o'
rdt_own 'a file moved after an ANSI-C escaped apostrophe blocks' 2 $'echo $\x27\\\x27\x27; mv src/a ../other/build/o; echo \\\x27; rm -rf ../other/build/o'
rdt_own 'a file moved in an unquoted heredoc before the delete blocks' 2 $'cat > /dev/null <<E\n$(mv src/a ../other/build/o)\nE\nrm -rf ../other/build/o'
rdt_own 'the git folder of the main worktree blocks' 2 'rm -rf ../repo/.git/logs' "$RDT_O"
rdt_own 'a HOME inside the worktree blocks' 2 'rm -rf ../other/build/o' "$RDT_G/repo" "HOME=$RDT_O/home"
expect_both 'own worktree: PowerShell keeps the refusal' 2 --tool PowerShell --cwd "$RDT_G/repo" \
  --command "Remove-Item -Recurse -Force '$RDT_O/node_modules'" -- "HOME=$RDT_AH"

if MSYS=winsymlinks:lnk ln -s "$RDT_G/foreign" "$RDT_O/build/out" 2>/dev/null && [[ -L "$RDT_O/build/out" ]]; then
  rdt_own 'a symlink out of the worktree is unlinked, allowed' 0 'rm -rf ../other/build/out'
  rdt_own 'a symlink out of the worktree with a trailing slash blocks' 2 'rm -rf ../other/build/out/'
  rdt_own 'a path through a symlink out of the worktree blocks' 2 'rm -rf ../other/build/out/build'
else
  rdt_skip "ln -s makes no real symlink on this host (3 cases)"
fi

rdt_real_git=$(command -v git)
rdt_git_stub() {
  mkdir -p "$TEST_TMPDIR/$1"
  printf '#!/usr/bin/env bash\ncase " $* " in *" status "*) %s ;; esac\nexec "%s" "$@"\n' "$2" "$rdt_real_git" >"$TEST_TMPDIR/$1/git"
  chmod +x "$TEST_TMPDIR/$1/git"
}
rdt_git_stub bin-git-bad 'exit 1'
rdt_git_stub bin-git-slow 'exec sleep 60'
rdt_own 'a failing git query blocks' 2 'rm -rf ../other/node_modules' "$RDT_G/repo" "PATH=$TEST_TMPDIR/bin-git-bad:$PATH"
guard_invoke --cwd "$RDT_G/repo" --command 'rm -rf ../other/node_modules' -- "HOME=$RDT_AH" "PATH=$TEST_TMPDIR/bin-git-slow:$PATH"
assert_exit 'own worktree: a git query that runs out of time blocks' 2 "$GUARD_RC"
assert_contains 'own worktree: the refusal says that time ran out' "$GUARD_ERR" "ran out of time"

rdt_repo "$RDT_G/filtered" && printf 'src/a filter=probe\nlib/b filter=Probe.Two\n' >"$RDT_G/filtered/.gitattributes" || exit 1
rdt_git "$RDT_G/filtered" add -A && rdt_git "$RDT_G/filtered" commit -q -m attributes || exit 1
rdt_git "$RDT_G/filtered" worktree add -q "$RDT_G/filtered-wt" -b filtered-wt || exit 1
printf '#!/usr/bin/env bash\necho ran >>"%s"\nexec cat\n' "$TEST_TMPDIR/filter-ran" >"$TEST_TMPDIR/filter"
chmod +x "$TEST_TMPDIR/filter"
rdt_git "$RDT_G/filtered" config filter.probe.clean "'$TEST_TMPDIR/filter'"
rdt_git "$RDT_G/filtered" config filter.probe.required true
rdt_git "$RDT_G/filtered" config filter.Probe.Two.process "'$TEST_TMPDIR/filter'"
touch -t 202001010101 "$RDT_G/filtered-wt/src/a" "$RDT_G/filtered-wt/lib/b"
rdt_own 'an unchanged folder with filters allowed' 0 'rm -rf ../filtered-wt/src ../filtered-wt/lib' "$RDT_G/filtered"
rdt_own 'filters allowed when GIT_CONFIG names another file' 0 'rm -rf ../filtered-wt/src' "$RDT_G/filtered" GIT_CONFIG=/dev/null
printf 'src/a filter=\377\n' >"$RDT_G/filtered/.git/info/attributes"
printf '[filter "\377"]\n\tclean = \047%s\047\n' "$TEST_TMPDIR/filter" >>"$RDT_G/filtered/.git/config"
rdt_own 'a filter name that is not valid UTF-8 allowed' 0 'rm -rf ../filtered-wt/src' "$RDT_G/filtered" LC_ALL=C.UTF-8
echo c >>"$RDT_G/filtered-wt/src/a"
rdt_own 'a changed folder with filters blocks' 2 'rm -rf ../filtered-wt/src' "$RDT_G/filtered"
assert_eq "own worktree: the guard runs no filter program" "" "$(cat "$TEST_TMPDIR/filter-ran" 2>/dev/null)"
rdt_git "$RDT_G/filtered" config 'filter.a=b.clean' "'$TEST_TMPDIR/filter'"
rdt_own 'a filter name that the guard cannot turn off blocks' 2 'rm -rf ../filtered-wt/lib' "$RDT_G/filtered"

mkdir -p "$RDT_O/deps/sub"
rdt_git "$RDT_O" update-index --add --cacheinfo "160000,$(git -C "$RDT_G/foreign" rev-parse HEAD),deps/sub" || exit 1
rdt_git "$RDT_O" commit -q -m submodule
rdt_own 'a folder that holds a submodule blocks' 2 'rm -rf ../other/deps'

mkdir -p "$RDT_G/forged/build" "$RDT_G/repo/.git/worktrees/forged"
printf '%s\n' "$RDT_G/forged/.git" >"$RDT_G/repo/.git/worktrees/forged/gitdir"
rdt_own 'a registry entry whose folder does not point back blocks' 2 'rm -rf ../forged/build'

rdt_why() {
  guard_invoke --cwd "$RDT_G/repo" --command "$1" -- "HOME=$RDT_AH"
  assert_contains "own worktree: the reason for '$1'" "$GUARD_ERR" "$2"
}
rdt_why 'rm -rf ../locked/build' 'in a locked worktree of this repository'
rdt_why 'rm -rf ../dirty/src' 'which holds modified or untracked files in another worktree of this repository'
rdt_why 'mv src/a ../other/build/o; rm -rf ../other/build/o' 'may move files there before the delete'
rdt_why 'git worktree remove --force ../other' 'Fix: run git worktree remove without --force.'

rdt_finish
