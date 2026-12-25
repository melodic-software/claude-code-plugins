# Own folders and inert text in `block-root-delete-target`

Cases that the guard judges more closely, because a plain refusal stopped ordinary work.

One rule decides them: a delete may lose only what git holds, what git ignores, or what the same
command made.

## A relative delete after a `cd`

The guard judges a relative path from every folder the shell can be in when the delete runs, and
refuses it when one of them is dangerous.

- **Dropped:** the folder of a subshell or substitution that has ended, and every earlier folder when
  the delete runs only after a plain `cd FOLDER` succeeded. So `(cd /; ls); rm -rf out`,
  `cd /; cd /tmp/x && rm -rf b` and `cd /tmp/x || exit 1; rm -rf b` are judged from one folder.
- **Kept:** both folders when the `cd` can fail. `cd /tmp/x; rm -rf b` is also judged from the folder
  before it, and `cd / && ls; rm -rf etc` is refused. The last command of a pipeline counts as run in
  the shell, as zsh does.
- **Every folder counts** when the command defines a function, sets an alias, has more than 256 simple
  commands, or runs the delete inside a substitution. A `cd` in `bash -c '…'` or `env -C` also
  still counts for later deletes.
- **Not seen:** in a loop, a `cd` that comes after the delete and moves its next round.

## Another worktree or an added folder

The guard allows a delete under the git toplevel of the session's folder. A recursive `rm` from the
Bash tool also passes in another worktree of the same repository, main or linked, and in a repository
below a folder that `permissions.additionalDirectories` names in the user's own `settings.json`, when
all of this holds. A project's settings do not count, and a `CLAUDE_CONFIG_DIR` inside the session's
repository is ignored, so a repository cannot widen its own limits.

- The path is strictly inside the worktree, and the `.git` of that worktree points back to its entry
  in the repository's registry.
- The worktree is not locked.
- `git status` reports no modified, staged or untracked file at the path. Files that git ignores do
  not count. No file there is marked `assume-unchanged` or `skip-worktree`. Letter case is ignored,
  because Windows and macOS ignore it. A path with a non-ASCII character or a Windows short name
  (`NODE_M~1`) stays refused.
- The path holds no submodule and is not in a repository of its own inside the worktree, and HOME is
  not in the worktree.
- The worktree and its git folder belong to the user who runs the session. The guard turns off the
  filter programs of the git configuration, so its check starts none of them. A file that a filter
  changes, such as a Git LFS file, can then count as modified when its timestamp changed, and the
  delete is refused. The check also fetches nothing, so the delete is refused when git needs an
  object that a partial clone does not hold.
- Every command before the delete is one that cannot move files into the folder (`cd`, `pushd`,
  `popd`, `mkdir`, `cp` without backup/link/recursive flags, `touch`, `echo`, `printf`, `cat`,
  `mktemp`, `ls`, `pwd`, `test`, `git worktree add --no-checkout`, `git rev-parse`, or a redirect),
  with no loop, function, trap, async background/coproc/pipe race, or uninspected program preceding
  or wrapping the delete.
- A path that does not exist yet passes, because the command itself then makes it.

Everything else stays refused, and so does the delete when a git query fails or runs out of time.
The check costs three git processes and a second parse, only for a path that was refused before.
A nested repository or registered worktree inside an ignored folder below the target is refused too.

## `git worktree remove --force`

A forced removal passes for a linked worktree strictly under a temp root, the scratchpad or an
allowed root, with its modified and untracked files. It stays refused when:

- the worktree is locked
- its `HEAD` is detached at a commit that no local branch and no remote-tracking branch holds
- git does not report that state

The guard reads the worktrees of the session's repository and of the one that a single `-C` selects.
The `-C` folder and the operand may be variables that the command sets to a literal. After such a
`-C`, a plain name is looked up in that repository, as git does. With a second `-C`, `--git-dir`,
`--work-tree` or `GIT_DIR`, only an absolute operand is judged, and a name is refused. Commits that
the same command makes before the removal are not seen.

A forced removal of a worktree elsewhere stays refused. Run it without `--force`: git then removes a
worktree whose only extra files are ignored ones, and refuses one that is locked or holds a modified
or untracked file ([git-worktree](https://git-scm.com/docs/git-worktree)).

## Caches

A delete passes strictly below the user's cache folder (`$XDG_CACHE_HOME` when it resolves strictly
below `HOME` to a cache folder outside the session's repository, else `~/.cache`), `~/.npm/_npx`,
`~/.npm/_cacache`, `/dev/shm`, and under WSL the Windows temp folder. The folders themselves and the
names that start with `claude` stay refused.

## `find` with a name

`find <folder> -name <name>` with `-delete`, `-exec rm`, or `-print0 | xargs -0 rm` is judged by what it selects,
when every way to the delete needs the name. The delete passes in a folder where a delete of the
content would pass, even when the folder holds a `.git`. It stays refused when the name can match
`.git`, a folder that git keeps in it (`hooks`, `objects`, `refs` and others) or the start folder,
when a piped delete omits NUL delimiters (`-print0` and `xargs -0`), when a file-writing action
(`-fprint`, `-fprintf`, `-fls`) or an unquoted brace or expansion is present, and when it selects
anything in a `.git` below the start folder, such as a branch of that name, or in a `.work/reaped`
recovery store there.
Directly in `/tmp` or `/var/tmp`, `-maxdepth 1 -name 'x*'` is judged like `rm -rf /tmp/x*`.

## Quoted heredocs and Python or Node programs

A heredoc with a quoted delimiter (`<<'EOF'`, `<<"EOF"`, `<<\EOF`) is classified once per command
by `quoted-text.jq` (`data`, `text`, `config`, `program`, or `shell`) so that non-shell bodies are
not scanned as Bash commands:

- **Data (`cat` or `tee` to a plain literal file that nothing in the command runs, copies, moves, or
  links):** set aside before shell parsing and excluded from the 16384-character shell ceiling and
  substitution count (applies to commands of at most 131,072 characters and 32 heredocs). Guards on
  GitHub-posted text still inspect every body up to 131,072 characters.
- **Python or Node programs (up to 65,536 characters, unless the program or command names git hooks,
  credentials, labels, or merges, or its output may reach a shell, in which case the 16,384-character
  ceiling stays):** lexed as programs by `block-root-delete-target`
  rather than scanned for arbitrary backtick spans. Plain strings, comments, or backticked delete
  examples that a Python or Node program only prints or stores pass when the program does not
  trigger shell-capable scanning, and single-file removals (`os.remove`, `os.unlink`, `unlinkSync`)
  pass just like non-recursive `rm` (except inside an f-string or template interpolation hole, where
  they are refused regardless of path). Actual recursive deleter calls (`shutil.rmtree`, `fs.rmSync`,
  `fs.rm`, `fs.rmdirSync`, `fs.rmdir`) and shell/process launchers (`os.system`, `subprocess.*`,
  `child_process.*`) are still judged, resolving names assigned once, joined paths, and temp
  folders. Backticked or `$(...)` delete text in any string is judged as shell whenever the program
  may start a shell in a way the guard cannot fully read (a launcher call with a non-literal
  argument, `shell=`, `eval`/`exec`, dynamic lookup such as `getattr`, or a shell name as a string),
  when its output may reach a shell, or when the body is a shell-run script (`perl`, `ruby`,
  `sh`/`bash`, or a file the same command executes); otherwise it is ignored.
- **Text and config/task files:** stay under the 16,384-character shell ceiling and are scanned for
  literal root, home, or system deletes in scripts the same command writes and runs, in
  startup/task files, and in text passed to `gh`, `git`, or `curl` or written to a file that a
  later command in the call uses.

Perl and Ruby execute backticks themselves, so backticks in Perl or Ruby programs are still judged
as shell.
