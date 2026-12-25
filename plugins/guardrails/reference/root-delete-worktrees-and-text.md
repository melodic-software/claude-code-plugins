# Own folders and inert text in `block-root-delete-target`

Cases that the guard judges more closely, because a plain refusal stopped ordinary work.

One rule decides them: a delete may lose only what git holds, what git ignores, or what the same
command made.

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

`git worktree remove --force` stays refused. Run it without `--force`: git then removes a worktree
whose only extra files are ignored ones, and refuses one that is locked or holds a modified or
untracked file ([git-worktree](https://git-scm.com/docs/git-worktree)).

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
