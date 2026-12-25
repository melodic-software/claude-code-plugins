#!/usr/bin/env bash

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
RDT_AB=""
trap 'rm -rf "$TEST_TMPDIR" "$RDT_AB"' EXIT
# shellcheck source=block-root-delete-target-fixtures.sh
source "$HOOK_DIR/block-root-delete-target-fixtures.sh"
unset CLAUDE_CONFIG_DIR GIT_SSH GIT_SSH_COMMAND

rdt_allowed_roots_fixture
RDT_G="$RDT_AB/trees"
RDT_S="$RDT_AB/session"
rdt_git() { git -C "$1" -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false -c core.hooksPath=/dev/null "${@:2}"; }
rdt_repo() {
  mkdir -p "$1/src" && git init -q "$1" && printf '.work/\n.venv/\n' >"$1/.gitignore" && echo a >"$1/src/a" &&
    rdt_git "$1" add -A && rdt_git "$1" commit -q -m init && mkdir -p "$1/.work/arms" "$1/.venv" "$1/new" && echo n >"$1/new/n"
}
if ! rdt_repo "$RDT_S" || ! rdt_repo "$RDT_G/two" || ! rdt_repo "$RDT_AB/beside" ||
  ! rdt_git "$RDT_G/two" worktree add -q "$RDT_G/linked" -b linked || ! mkdir -p "$RDT_G/linked/.work/x" "$RDT_G/plain/x" "$RDT_AH/.claude"; then
  echo "FAIL: the repositories of this test could not be created"
  exit 1
fi
if ! rdt_git "$RDT_S" branch topic-one || ! rdt_repo "$RDT_S/nested/repo" || ! rdt_git "$RDT_S/nested/repo" branch topic-two; then
  echo "FAIL: the branches of this test could not be created"
  exit 1
fi
for rdt_n in .work/reaped/2026/a.tar.gz nested/repo/.work/reaped/b.zip plain/.work/reaped/c.whl; do
  mkdir -p "$RDT_S/${rdt_n%/*}" && echo r >"$RDT_S/$rdt_n" || exit 1
done
rdt_git "$RDT_G/two" worktree add -q "$RDT_G/relative" -b relative && mkdir -p "$RDT_G/relative/.work/x" "$RDT_G/relative/new" &&
  echo n >"$RDT_G/relative/new/n" || exit 1
realpath --relative-to="$RDT_G/two/.git/worktrees/relative" "$RDT_G/relative/.git" >"$RDT_G/two/.git/worktrees/relative/gitdir" || exit 1
printf 'gitdir: ../two/.git/worktrees/relative\n' >"$RDT_G/relative/.git"
jq -n --arg d "$RDT_G" '{permissions: {additionalDirectories: ["relative", "/", "~", $d]}}' >"$RDT_AH/.claude/settings.json"

rdt_added() { expect_both "own folders: $1" "$2" --cwd "$RDT_S" --command "${3//@/$RDT_G}" -- "HOME=$RDT_AH" "${@:4}"; }
while IFS='|' read -r rdt_want rdt_name rdt_cmd; do
  rdt_added "$rdt_name" "$rdt_want" "${rdt_cmd//\\|/|}"
done <<'EOF'
0|an ignored folder after a cd|cd @/two && rm -rf .work/arms && ls
0|an ignored folder beside other work|cd @/two; rm -rf .venv; git status --short
0|an ignored folder in a linked worktree|rm -rf @/linked/.work/x
0|an ignored folder in a linked worktree with relative links|rm -rf @/relative/.work/x
2|an untracked folder in a linked worktree with relative links|rm -rf @/relative/new
0|an unchanged tracked folder|rm -rf @/two/src
0|a folder that the command itself makes|mkdir -p @/two/.work/b; cp a @/two/.work/b; rm -rf @/two/.work/b
0|a path in a worktree that does not exist yet|git worktree add --no-checkout @/later; rm -rf @/later/.work
2|a hook-running git worktree add before a delete|git worktree add --detach @/later; rm -rf @/two/.work/arms
2|a spoofed --no-checkout after -- in git worktree add|git worktree add -- --no-checkout @/later; rm -rf @/two/.work/arms
2|a --checkout override after --no-checkout in git worktree add|git worktree add --no-checkout --checkout @/later --detach; rm -rf @/two/.work/arms
2|a --no-checkout consumed by --reason in git worktree add|git worktree add --lock --reason --no-checkout @/later --detach; rm -rf @/two/.work/arms
2|an abbreviated --reas consuming --no-checkout in git worktree add|git worktree add --lock --reas --no-checkout @/later --detach; rm -rf @/two/.work/arms
2|an abbreviated --c checkout override in git worktree add|git worktree add --no-checkout --c @/later --detach; rm -rf @/two/.work/arms
0|a folder that mktemp makes outside the temp folder|D=$(mktemp -d @/tmpXXXX); touch $D/a; rm -rf "$D"
2|a file moved into a folder that mktemp makes outside the temp folder|D=$(mktemp -d @/tmpXXXX); mv src/a "$D"; rm -rf "$D"
2|an untracked folder|rm -rf @/two/new
2|a repository itself|rm -rf @/two
2|a repository itself after a cd|cd @/two && rm -rf .
2|the git folder|rm -rf @/two/.git
2|the additional directory itself|rm -rf @
2|every folder of the additional directory|rm -rf @/*
2|a folder in no repository|rm -rf @/plain
2|a file moved in before the delete|mv src/a @/two/.work/arms/; rm -rf @/two/.work/arms
2|a file moved to a path that does not exist yet|mv src/a @/later; rm -rf @/later
2|a repository beside the additional directory|rm -rf @/../beside/.work
2|a parent of a folder that mktemp makes|D=$(mktemp -d @/plain/tmpXXXX); rm -rf "$D/.."
0|folders that find selects by name|find . -name __pycache__ -not -path './node_modules/*' -prune -exec rm -rf {} +
0|files that find selects by a pattern|find . -type f -name '*.pyc' -delete
0|folders that find hands to xargs by name|find . -name __pycache__ -print0 \| xargs -0 rm -rf
0|either of two names|find . -type d \( -name __pycache__ -o -name .pytest_cache \) -prune -exec rm -rf {} +
0|a name behind a skipped folder|find . -path ./.git -prune -o -name __pycache__ -exec rm -rf {} +
0|a name in an unchanged folder of another repository|find @/two/src -name x -delete
2|everything that find sees|find . -exec rm -rf {} +
2|everything but one name|find . ! -name keep -exec rm -rf {} +
2|everything but one name in a group|find . -not \( -name keep \) -exec rm -rf {} +
2|one name or everything else|find . \( -name keep -o -type d \) -exec rm -rf {} +
2|a name only before the or|find . -name keep -prune -o -exec rm -rf {} +
2|a printed name before everything else|find . -name keep -print -o -delete
2|everything else after a harmless command|find . -name keep -exec echo {} \; -o -exec rm -rf {} +
2|a name in only the last alternative handed to xargs|find . -type d -o -name x \| xargs rm -rf
2|a delete in a group beside the name|find . \( -name keep -o -delete \)
2|a name that is the value of another test|find . -newer -name -delete
2|a test that find does not document|find . -unknown -name x -delete
0|a name before a printed name|find . -name x -print -o -name y -delete
0|a name before a group with the delete|find . -name x \( -type f -delete -o -print \)
0|a name with the errors discarded|find . -name x -delete 2>/dev/null
2|a folder of git objects by name|find . -name ab -exec rm -rf {} +
2|an uppercase-only pattern that selects HEAD|find . -name '[[:upper:]]*' -delete
2|a negated lowercase pattern that selects HEAD|find . -name '[!a-z0-9.]*' -delete
2|an unquoted brace expansion in a find name|find . -name {x,-o} -delete
2|a find with -fprint targeting .git/config|find . -name '*.pyc' -fprint .git/config -delete
2|a find with -fprintf targeting .git/config|find . -name '*.pyc' -fprintf .git/config '%p\n' -delete
2|a piped find without NUL delimiters|find . -name 'cache*' \| xargs rm -rf
2|a piped find with -print0 but xargs without -0|find . -name 'cache*' -print0 \| xargs rm -rf
2|a piped find without -print0 but xargs with -0|find . -name 'cache*' \| xargs -0 rm -rf
0|a piped find with -print0 through grep -z to xargs -0|find . -name '__pycache__' -print0 \| grep -zv keep \| xargs -0 rm -rf
2|a piped find with -print0 through grep without -z to xargs -0|find . -name '__pycache__' -print0 \| grep -v keep \| xargs -0 rm -rf
2|a piped find with -print0 through grep -ez (z is pattern, not -z) to xargs -0|find . -name '*.tmp' -print0 \| grep -ez \| xargs -0 rm -rf
2|a piped find with -print0 into parallel -j10 (0 is job count, not -0)|find . -name '*.tmp' -print0 \| parallel -j10 rm -rf
2|a branch by name|find . -name topic-one -exec rm -rf {} +
2|a branch by a pattern in another letter case|find . -iname 'TOPIC-*' -delete
2|a branch of a repository below the start folder|find nested -name topic-two -delete
2|a branch by name handed to xargs|find . -name topic-one \| xargs rm -rf
0|a branch name below a folder without git data|find src -name topic-one -delete
2|an archive of the recovery store by a pattern|find . -name '*.tar.gz' -delete
2|an archive of the recovery store handed to xargs|find . -name '*.tar.gz' \| xargs rm -rf
2|a folder of the recovery store by name|find .work -name 2026 -exec rm -rf {} +
2|the recovery store of a repository below the start folder|find nested -name '*.zip' -delete
0|a pattern that selects nothing in the recovery store|find . -name '*.rar' -delete
0|a pattern of the recovery store below another folder|find src -name '*.tar.gz' -delete
0|a folder named like the recovery store in no repository root|find plain -name '*.whl' -delete
2|a git folder beside a selected file|find . -name package.json -execdir rm -rf .git \;
2|an uninspected exec beside -delete|find . -name cache -exec truncate -s 0 .git/config \; -delete
2|the git folder of a selected folder|find . -name proj -exec rm -rf {}/.git \;
2|the parent of a selected folder|find . -name x -exec rm -rf {}/.. \;
2|the parent of a selected file via xargs replace|find . -name x -print0 \| xargs -0 -I{} rm -rf {}/../..
0|the exact selected file via xargs replace|find . -name x -print0 \| xargs -0 -I{} rm -rf {}
2|a shell invoked by xargs with -0|find . -name package.json -print0 \| xargs -0 -n1 sh -c 'rm -rf "$0/../.git"'
2|the parent of a selected file via parallel dirname|find . -name package.json -print0 \| parallel -0 rm -rf {//}
2|a shell invoked by parallel with -0|find . -name package.json -print0 \| parallel -0 sh -c 'rm -rf "$1/../.git"' _ {}
2|the parent of a selected file via parallel --dnr|find . -name package.json -print0 \| parallel -0 --dnr ,, rm -rf ,,
2|a custom parallel -i replace string|find . -name package.json -print0 \| parallel -0 -i,, rm -rf ,,/..
2|a custom parallel --replace string|find . -name package.json -print0 \| parallel -0 --replace=,, rm -rf ,,/..
0|the exact selected file via parallel|find . -name x -print0 \| parallel -0 rm -rf {}
0|the exact selected file via parallel with -j 4|find . -name __pycache__ -print0 \| parallel -0 -j 4 rm -rf
2|parallel changing working directory with --wd|find . -name hosts -print0 \| parallel -0 --wd=/etc rm -rf
2|parallel with bare --max-lines from a file|cat list \| parallel --max-lines rm -rf
2|a fixed folder for each selected name|find . -name x -exec rm -rf ~ \;
0|an option before the selected name|find . -name x -exec rm -rf -- {} \;
2|a leading-dash operand after -- in -exec rm|find . -name cache -exec rm -rf -- -/../.git {} +
2|a selected folder that holds a repository|find . -name repo -exec rm -rf {} +
2|a selected folder above a repository|find . -name nest\* -exec rm -rf {} +
2|a file moved into a folder that find empties|mv src/a @/two/build/; find @/two/build -name a -delete
2|a file moved into a folder that a list empties|mv src/a @/two/build/; find @/two/build -name a \| xargs rm -rf
2|a file moved into a partly quoted folder|mv src/a @/two/build/; rm -rf "@"/two/build
2|a file moved into a folder with an escaped space|mv src/a @/two/build/; rm -rf @/two/build @/two/my\ dir
2|the git folder by name|find . -name .git -exec rm -rf {} +
2|the git folder by pattern|find . -name '.g*' -exec rm -rf {} +
2|any name|find . -name '*' -delete
2|the hooks folder by name|find . -name hooks -exec rm -rf {} +
2|a name in a repository of another folder|find @/two -name x -delete
2|a name below every worktree|find @ -name x -exec rm -rf {} +
2|a name below the home folder|find ~ -name x -exec rm -rf {} +
2|a name below the root|find / -name x -delete
2|a name below the temp folder|find /tmp -name x -delete
0|named entries of the temp folders|find /var/tmp /tmp -maxdepth 1 -name 'my-round-4*' -exec rm -rf {} +
2|entries of the temp folder that may be Claude's|find /tmp -maxdepth 1 -name 'c*' -exec rm -rf {} +
2|entries of the temp folder in any letter case|find /tmp -maxdepth 1 -iname 'my-round-4*' -exec rm -rf {} +
2|a deeper name below the temp folder|find /tmp -maxdepth 2 -name 'my-round-4*' -exec rm -rf {} +
2|a second maxdepth overriding maxdepth 1 below the temp folder|find /tmp -maxdepth 1 -maxdepth 8 -name 'my-round-4*' -delete
2|a spoofed maxdepth 1 after a bare plus inside -exec|find /tmp -name 'my-r*' -exec echo + -maxdepth 1 \; -delete
2|a spoofed maxdepth 1 as the argument of find -D|find -D -maxdepth 1 /tmp -name 'my-r*' -delete
2|a git branch rename before find -name -delete|git branch -m topic cache; find . -name cache -delete
2|a git worktree add -b creating metadata before find -name|git worktree add --no-checkout -b cache /tmp/cache; find . -name cache -exec rm -rf {} +
0|an unlisted command before find -name in a plain subfolder|make && find src -name '*.o' -delete
0|an unlisted command before find -name in a temp subfolder|make && find /tmp/my-build -name '*.o' -delete
2|a pattern that also selects the start folder|find @/two -name 'tw*' -exec rm -rf {} +
2|a pattern that selects the start folder behind a slash|find ../session/ -name 'sess*' -exec rm -rf {} +
2|a pattern that selects the start folder behind two slashes|find ../session// -name 'sess*' -exec rm -rf {} +
2|a pattern that selects the current folder|find . -name '?' -exec rm -rf {} +
0|a cache folder|rm -rf ~/.cache/mine.abc1
0|a folder of the npx cache|rm -rf ~/.npm/_npx/b040de3f
0|a folder in shared memory|rm -rf /dev/shm/mine-1
0|a folder in the Windows temp folder|rm -rf /mnt/c/Users/me/AppData/Local/Temp/mine
2|the cache folder itself|rm -rf ~/.cache
2|everything in the cache folder|rm -rf ~/.cache/*
2|the cache of Claude Code|rm -rf ~/.cache/claude-cli-nodejs
2|the npm folder|rm -rf ~/.npm
2|a path that climbs out of the cache folder|rm -rf ~/.cache/../Documents
2|the shared memory folder|rm -rf /dev/shm
2|the Windows temp folder|rm -rf /mnt/c/Users/me/AppData/Local/Temp
2|the Windows application folder|rm -rf /mnt/c/Users/me/AppData/Local/mine
2|the home folder|rm -rf ~
EOF
rdt_added 'a cache variable that names the home folder' 2 'rm -rf ~/notes' "XDG_CACHE_HOME=$RDT_AH"
rdt_added 'a cache variable that names a folder outside HOME' 2 "rm -rf $RDT_AB/xdg/mine" "XDG_CACHE_HOME=$RDT_AB/xdg"
rdt_added 'a cache variable that names a non-cache folder under HOME' 2 'rm -rf ~/Documents/mine' "XDG_CACHE_HOME=$RDT_AH/Documents"
rdt_added 'a cache variable that names a cache folder under HOME' 0 'rm -rf ~/my-cache/mine' "XDG_CACHE_HOME=$RDT_AH/my-cache"

rdt_git "$RDT_G/two" worktree add -q "$RDT_G/two/.work/nested-wt" -b nested-wt || exit 1
rdt_added 'an ignored folder in an added repo that holds a registered worktree' 2 'rm -rf @/two/.work'
rdt_repo "$RDT_G/two/.venv/nested-repo" || exit 1
rdt_added 'an ignored folder in an added repo that holds an independent nested repo' 2 'rm -rf @/two/.venv'

RDT_CL_BASE="$TEST_TMPDIR/claude-test"
RDT_CL_SESS_A="$RDT_CL_BASE/-rdt-proj/sess-a/scratchpad"
RDT_CL_SESS_B="$RDT_CL_BASE/-rdt-proj/sess-b"
expect_both 'own folders: find in another session dir matching scratchpad blocks' 2 \
  --payload "$(rdt_pl "find '$RDT_CL_SESS_B' -name scratchpad -exec rm -rf {} +" "$RDT_S" "$RDT_CL_SESS_A")"
expect_both 'own folders: find in another session dir matching a file blocks' 2 \
  --payload "$(rdt_pl "find '$RDT_CL_SESS_B' -name x -delete" "$RDT_S" "$RDT_CL_SESS_A")"
expect_both 'own folders: find -print0 | xargs -0 in another session dir blocks' 2 \
  --payload "$(rdt_pl "find '$RDT_CL_SESS_B' -name x -print0 | xargs -0 rm -rf" "$RDT_S" "$RDT_CL_SESS_A")"

rdt_repo "$RDT_G/partial" || exit 1
printf '#!/usr/bin/env bash\necho ran >>"%s"\nexit 1\n' "$TEST_TMPDIR/ssh-ran" >"$TEST_TMPDIR/ssh"
chmod +x "$TEST_TMPDIR/ssh"
rdt_n=$(git -C "$RDT_G/partial" rev-parse 'HEAD^{tree}') && rm -f "$RDT_G/partial/.git/objects/${rdt_n:0:2}/${rdt_n:2}" || exit 1
for rdt_n in core.repositoryformatversion=1 extensions.partialClone=origin remote.origin.promisor=true \
  remote.origin.url=ssh://host.invalid/x protocol.ssh.allow=always "core.sshCommand='$TEST_TMPDIR/ssh'"; do
  git -C "$RDT_G/partial" config "${rdt_n%%=*}" "${rdt_n#*=}" || exit 1
done
rdt_added 'a repository whose objects are missing' 2 'rm -rf @/partial/.work/arms'
assert_eq "own folders: the guard fetches no missing object" "" "$(cat "$TEST_TMPDIR/ssh-ran" 2>/dev/null)"

printf '{' >"$RDT_AH/.claude/settings.json"
rdt_added 'an unreadable settings file grants nothing' 2 'rm -rf @/two/.venv'
mkdir -p "$RDT_S/.claude"
jq -n --arg d "$RDT_G" '{permissions: {additionalDirectories: [$d]}}' | tee "$RDT_S/.claude/settings.json" >"$RDT_S/.claude/settings.local.json"
rm "$RDT_AH/.claude/settings.json"
rdt_added 'the settings files of a project grant nothing' 2 'rm -rf @/two/.venv'
rdt_added 'a CLAUDE_CONFIG_DIR inside the project grants nothing' 2 'rm -rf @/two/.venv' "CLAUDE_CONFIG_DIR=$RDT_S/.claude"
mkdir -p "$TEST_TMPDIR/nongit/.claude"
jq -n --arg d "$RDT_G" '{permissions: {additionalDirectories: [$d]}}' >"$TEST_TMPDIR/nongit/.claude/settings.json"
expect_both 'own folders: a CLAUDE_CONFIG_DIR inside a non-git cwd grants nothing' 2 --cwd "$TEST_TMPDIR/nongit" \
  --command "rm -rf '$RDT_G/two/.venv'" -- "HOME=$RDT_AH" "CLAUDE_CONFIG_DIR=$TEST_TMPDIR/nongit/.claude"

rdt_drive_probe=$(
  bash -c '
    set -euo pipefail
    source "$1/hook-path.sh"
    source "$1/block-root-delete-target-state.sh"
    source "$1/block-root-delete-target-resolve.sh"
    source "$1/block-root-delete-target-paths.sh"
    source "$1/block-root-delete-target-judge-tree.sh"
    source "$1/block-root-delete-target-own-folders.sh"
    rdt_init_state
    RDT_T0=-1
    repo=sentinel gd=sentinel
    rdt_repository_to repo gd "C:/a/b"
    printf "repo=%s|" "$repo"
    rdt_repository_to repo gd "C:/work/plain/x"
    printf "repo2=%s|" "$repo"
    RDT_HOME="$2"
    RDT_WIN=1
    mkdir -p "$2/.claude"
    jq -n "{permissions: {additionalDirectories: [\"C:\\\\alpha\\\\gamma\"]}}" >"$2/.claude/settings.json"
    unset CLAUDE_CONFIG_DIR
    RDT_RES["C:/alpha/gamma"]="C:/alpha/gamma"
    RDT_WMAP["C:/alpha/gamma"]="C:/alpha/gamma"
    RDT_RES["$RDT_HOME"]="$RDT_HOME"
    RDT_WMAP["$RDT_HOME"]="$RDT_HOME"
    if rdt_in_added_dir "c:/alpha/gamma/two/.venv"; then printf "bs=yes"; else printf "bs=no"; fi
  ' _ "$HOOK_DIR" "$TEST_TMPDIR/winhome"
)
assert_eq "own folders: drive-letter walk terminates and backslash additionalDirectories matches" "repo=|repo2=|bs=yes" "$rdt_drive_probe"

if ln -s "$RDT_AB/beside" "$RDT_AH/.cache-target" 2>/dev/null && mkdir -p "$RDT_AH/.cache" && ln -s "$RDT_AB/beside" "$RDT_AH/.cache/out" && [[ -L "$RDT_AH/.cache/out" ]]; then
  rdt_added 'a link in the cache folder' 0 'rm -rf ~/.cache/out'
  rdt_added 'a path through a link in the cache folder' 2 'rm -rf ~/.cache/out/src'
else
  rdt_skip "ln -s makes no real symlink on this host (2 cases)"
fi

rdt_finish
