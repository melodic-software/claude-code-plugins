# Own worktrees and inert text in `block-root-delete-target`

Two cases that the guard judges more closely, because a plain refusal stopped ordinary work.

## Another worktree of the session's repository

The guard allows a delete under the git toplevel of the session's folder. A recursive `rm` from the
Bash tool also passes in another worktree of the same repository, main or linked, when all of this
holds:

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
  delete is refused.
- The command holds nothing but `cd` and `rm`, and redirects only to `/dev/null` or a descriptor, so
  nothing in it can write to the folder.

Everything else stays refused, and so does the delete when a git query fails or runs out of time.
The check costs three git processes and a second parse, only for a path that was refused before. Not
seen: a clone deeper in an ignored folder that the command deletes.

`git worktree remove --force` stays refused. Run it without `--force`: git then removes a worktree
whose only extra files are ignored ones, and refuses one that is locked or holds a modified or
untracked file ([git-worktree](https://git-scm.com/docs/git-worktree)).

## Quoted heredocs and Python or Node programs

A heredoc with a quoted delimiter (`<<'EOF'`, `<<"EOF"`, `<<\EOF`) is classified once per command
by `quoted-text.jq` (`data`, `text`, `config`, `program`, or `shell`) so that non-shell bodies are
not scanned as Bash commands:

- **Data (`cat` or `tee` to a plain literal file that nothing in the command runs, copies, moves, or
  links):** set aside before shell parsing and excluded from the command length limit and
  substitution count. Guards on GitHub-posted text still inspect every body up to 131,072
  characters.
- **Python or Node programs (up to 65,536 characters):** lexed as programs by `block-root-delete-target`
  rather than scanned for arbitrary backtick spans. Plain strings, comments, or backticked delete
  examples that a Python or Node program only prints or stores pass, and single-file removals
  (`os.remove`, `os.unlink`, `unlinkSync`) pass just like non-recursive `rm`. Actual recursive
  deleter calls (`shutil.rmtree`, `fs.rmSync`, `fs.rm`, `fs.rmdirSync`, `fs.rmdir`) and shell/process
  launchers (`os.system`, `subprocess.*`, `child_process.*`) are still judged, resolving names
  assigned once, joined paths, and temp folders. Backticked text is judged as shell only when the
  program passes it into an execution call or when the body is a shell-run script (`perl`, `ruby`,
  `sh`/`bash`, or a file the same command executes).
- **Text and config/task files:** scanned for literal root, home, or system deletes in scripts the
  same command writes and runs, and in startup/task files.

Perl and Ruby execute backticks themselves, so backticks in Perl or Ruby programs are still judged
as shell.
