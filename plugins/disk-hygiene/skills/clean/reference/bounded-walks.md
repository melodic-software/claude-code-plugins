# Sizing a tree, and bounding any other walk

Size a tree with the engine `scan`. `--sizes-only` returns per-child totals in `children_rollup`,
exact when `rollup_precision` is `exact` ([scan-flags.md](scan-flags.md#--sizes-only)), and an
inventory scan records each entry's `logical_size` in the snapshot. The scan covers every target
the skills accept, so it replaces a hand-written `du`, `ls -R`, `find` or `robocopy` walk.

## While a clean run is open, or when `disk_hygiene_enabled` is false (audit-only mode)

"Audit-only mode" here means `disk_hygiene_enabled` is false. It does not mean the
[audit skill](../../audit/SKILL.md), which loads no hooks.

On the Bash lane the belt admits only the literal read-only shapes in the clean skill's Gotchas
([SKILL.md](../SKILL.md#gotchas)): an absolute-path head, no wrapper, no operator. A `timeout` or
`exec` wrapper is denied there, so a walk cannot be bounded. The same holds with no run open when
`disk_hygiene_enabled` is false and the clean skill is loaded. Size with the engine scan only. Keep an
admitted `ls`, `stat` or `find -maxdepth 1` call to one directory, and run no `du`, no recursive
`ls` or `find`, and no tree walk through the PowerShell tool.

## A walk outside the engine and outside a run

These rules hold on Windows (Git Bash) only, for a walk outside the engine over a tree the engine
refuses as a target for a reason other than its size or a protection. They do not cover Linux or
macOS. Why: [anthropics/claude-code#101012](https://github.com/anthropics/claude-code/issues/101012).

A tree the skills gate is never walked by hand, on any platform: it keeps its existing flow.

- A `large-target-confirmation-required` status: scan with `--max-depth`, or pass
  `--confirmed-large-scan` only after a person's answer.
- A `root-children-selection-required` status, an OS-managed volume root or a mount point: use
  `--root-children` ([scan-flags.md](scan-flags.md#--root-children-and---root-child)).
- A symlink or a Windows reparse point: stop, and report it.

For any other walk:

- Bound every walk with `/usr/bin/timeout <N>`, never a bare `timeout`, `<N>` in seconds and
  shorter than the Bash tool call's own `timeout` (read that parameter's unit in the tool's
  schema).
- Start a background walk as `exec /usr/bin/timeout <N> <command>`, so no shell sits between the
  tool and the walk, and the walk stops after `<N>` seconds.
- Run at most 2 walks at once, and never one over a tree another walk already covers.
- List a large folder with `command ls`, without `-F`, so no shell alias of `ls` applies.
- Size with `robocopy /L` only at `/MT:4` or lower. Prefix the call with `MSYS2_ARG_CONV_EXCL='*'`,
  so robocopy's switches reach it unconverted, and give the source in Windows form (`C:/...` or
  `C:\...`), never `/c/...`, since that prefix leaves every argument unconverted. The prefix comes
  first, before `exec` and `/usr/bin/timeout`:

  ```text
  MSYS2_ARG_CONV_EXCL='*' exec /usr/bin/timeout <N> robocopy "C:/<source>" NUL /L /S /BYTES /NFL /NDL /MT:4
  ```

  A non-zero robocopy exit code is not by itself a failure: read it against robocopy's exit-code
  table before you treat a sizing as failed.
- When done, list processes with `ps -W` and stop each leftover `du`, `ls`, `robocopy` or `find`
  walk you started by the WINPID it shows, with `taskkill //F //PID <WINPID>`. Never use a plain
  `kill` for this: it takes the `PID` column, not the `WINPID` one.

Sources:
[POSIX `command`](https://pubs.opengroup.org/onlinepubs/9799919799/utilities/command.html)
(alias substitution and `command`);
[POSIX Shell Command Language, `exec`](https://pubs.opengroup.org/onlinepubs/9799919799/utilities/V3_chap02.html)
(`exec` with a utility operand);
[timeout(1)](https://man7.org/linux/man-pages/man1/timeout.1.html) (the duration and what happens
when it ends);
[MSYS2 filesystem paths](https://www.msys2.org/docs/filesystem-paths/) (argument conversion and
`MSYS2_ARG_CONV_EXCL`);
[robocopy, exit (return) codes](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/robocopy#exit-return-codes);
[anthropics/claude-code#101012](https://github.com/anthropics/claude-code/issues/101012)
(`ps -W` and the WINPID).
