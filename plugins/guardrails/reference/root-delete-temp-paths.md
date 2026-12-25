# Temp paths `block-root-delete-target` allows

The guard allows a recursive delete strictly under a temp root. This page says how it reads a
wildcard, a `mktemp` name and a variable that the command sets.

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

An entry that another program creates between the check and the delete is not judged.

## A link that the same command creates

The guard reads the disk before the command runs, so it also reads each `ln -s` in the command. A
delete that goes through such a link is judged once more as the path behind the link.

- **Refused:** `ln -s ~ /tmp/x; rm -rf /tmp/x/`, `rm -rf /tmp/x/repo` after it, and `rm -rf /tmp/x-*/`
  when the wildcard matches the name of the link.
- **Allowed:** `rm -rf /tmp/x`, which removes only the link, and a delete of the folder that holds the link.
- **The folder form:** `ln -s a /tmp/x` makes `/tmp/x/a` when `/tmp/x` is a folder, so both paths count as links.
  `ln -s "$PWD" /tmp/x/` makes a link with the name of the working directory.
- **Two `mktemp` folders:** a link in `"$A"` does not count for a delete in `"$B"` when the command sets each
  name only with `$(mktemp ...)`. After `B=$A`, a loop over the name or a `read`, it counts for both.
- **Order:** a link counts only for a delete after it. In a command with a loop, a function or a trap,
  every link counts for every delete.
- **Not read:** a link that another program makes (`cp -s`, `mklink`, `New-Item`, a script), and a link
  that the delete reaches by another spelling of its folder.

## A variable that the command sets

`D=$(mktemp -d); rm -r "$D"` passes, because `$D` names a folder that the command itself creates.
`T=/tmp/probe; rm -rf "$T/a"` passes, because the path is known. The guard follows the command in run
order and keeps every value the name can have. It judges the delete once for each value, as if the
path were written out, and refuses it when one value is dangerous.

- **Kept:** a subshell, an `if`, a loop, a function call, a `cd`, a heredoc and an unrelated `export`
  do not end the reading.
- **Lost:** a name that `read` or `unset` lists, every name after `eval` or `source`, and a value that
  comes from another program, such as `$(cat file)`. Then `rm -rf "$T"` and `rm -rf $T/a` are refused,
  unless the command sets the name again. A fully quoted `"$T/a"` is judged as if `T` were never set, so
  it is not refused for this reason.
- **After `eval` or `source`:** a command word that is no program on `PATH` loses every value too,
  because it can be a function that the guard has not seen. A trap, an `IFS` value or a name attribute that a
  sourced file sets is not seen.
- **A `cd` that can skip the assignment:** in `cd dir && D=$(mktemp -d); rm -r "$D"` a failed `cd`
  skips the assignment, and the delete runs with an older `D`. So this is refused. Join the delete
  with `&&` too, or write `cd dir || exit` first.
- **A redirect on a group:** `{ D=$(mktemp -d); } > file` can fail before `mktemp` runs, so the name
  keeps no reading after it.
- **A `mktemp` that fails:** the name is then empty. `rm -rf "$D/"` after a `;` is refused, because it
  would mean `/`. `rm -rf "$D/x"` is refused when `/x` is a system folder or exists on the machine.
- **A `mktemp` below a `TMPDIR` that the command sets:** a quoted `"$D/../x"` is judged as the path below
  that `TMPDIR`.
- **A loop that may run no round:** after `for T in $A`, an empty `$A` leaves the older `T`, so that value
  is judged too.
- **A relative value in a function or loop:** it is refused when a later `cd` has run before the delete,
  because the value then names another folder.
- **Not read:** a variable in a nested `bash -c` script, `$PWD`, and a loop over a file pattern.
- **Python:** a name that Python code takes from `tempfile` is not read, so `os.unlink(f.name)` stays
  refused. Reading Python variables would add a second parser to this guard for a rare case.
