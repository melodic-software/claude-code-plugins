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

## Backticks in a Python or Node program

A heredoc with a quoted delimiter that feeds plain `python3 -` or `node -` holds a program, not shell
text. The guard still reads the text between backticks in it as shell, because the program can hand
it to one. Text that Bash cannot parse, such as `` `rm (x)` ``, is ignored when the program has no
way to start a shell or evaluate code:

- **Python:** every import is on a short list of standard modules, such as `os`, `json` and `pathlib`,
  and no name such as `system`, `popen`, `exec`, `eval`, `getattr` or `__dict__` occurs, in code or text.
- **Node:** every `require` and `import` names a module such as `fs` or `path`, and no name such as
  `child_process`, `eval`, `Function` or `constructor` and no computed member access occurs.

When the guard cannot tell, or after 32 such texts or lines that name a delete command, it refuses as before. Text that Bash can parse is always judged, so
`` `rm -rf /` `` in such a program is refused. Perl and Ruby run backticks themselves, so nothing
changes there.
