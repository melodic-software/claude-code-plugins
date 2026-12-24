# Temp paths `block-root-delete-target` allows

The guard allows a recursive delete strictly under a temp root. This page says how it reads a
wildcard and a `mktemp` name there.

## A wildcard directly under a temp root

`rm -rf /tmp/probe-*` passes when each entry the wildcard matches would pass written out, and when
nothing matches. So a match that holds a `.git` is refused. The first character of the name must be
none of `*`, `?`, `[` and `.`, and the name must hold no other glob syntax, such as `@(...)`. In a
PowerShell command, and in a word that holds a quote or a backslash, it must also hold no `[`.

These stay refused:

- a wildcard that can match Claude Code's temp tree, such as `/tmp/c*`, also when that tree is absent
- a wildcard directly in the session scratchpad, in a job's `tmp` or in Claude Code's temp tree
- a match that is a symlink out of the allowed roots, when the operand ends in `/`
- a wildcard that matches more than 256 entries
- a wildcard given to `git worktree remove --force`

An entry that appears between the check and the delete is not judged.

## A `mktemp` name

`D=$(mktemp -d); rm -r "$D"` passes, because `$D` names a folder that the command itself creates.

- **Heredoc:** one in the same command keeps that reading when its delimiter is quoted, its body
  holds no backtick and no `$(`, and it feeds a program that is known not to be a shell, such as
  `cat`, `tee`, `python3`, `node` or `git commit`. A pipe may lead only to such programs.
- **`cd`:** it keeps that reading when `mktemp` has no template. A relative template
  (`mktemp -d build.XXXXXX`) with a `cd` stays refused, because the name then depends on the folder.
- **A `cd` that can skip `mktemp`:** in `cd dir && D=$(mktemp -d); rm -r "$D"` a failed `cd` skips the
  assignment, and the delete runs with an older `D`. So this is refused. Join the delete with `&&`
  too, or write `cd dir || exit` first.
- **A redirect on a group:** `{ D=$(mktemp -d); } > file` can fail before `mktemp` runs, so the name
  keeps no reading after it.
- **Python:** a name that Python code takes from `tempfile` is not read, so `os.unlink(f.name)` stays
  refused. Reading Python variables would add a second parser to this guard for a rare case.
