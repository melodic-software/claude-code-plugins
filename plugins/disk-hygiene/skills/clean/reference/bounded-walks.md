# Sizing a tree, and bounding any other walk

Size a tree with the engine `scan`. `--sizes-only` returns per-child totals in `children_rollup`,
exact when `rollup_precision` is `exact` ([scan-flags.md](scan-flags.md#--sizes-only)), and an
inventory scan records each entry's `logical_size` in the snapshot. The scan covers every target
the skills accept, so it replaces a hand-written `du`, `ls -R`, `find` or `robocopy` walk.

## While a clean run is open, or in audit-only mode

On the Bash lane the belt admits only the literal read-only shapes in the clean skill's Gotchas
([SKILL.md](../SKILL.md#gotchas)): an absolute-path head, no wrapper, no operator. A `timeout` or
`exec` wrapper is denied there, so a walk cannot be bounded. The same holds with no run open when
the kill switch is off (audit-only mode) and the clean skill is loaded. Size with the engine scan
only. Keep an admitted `ls`, `stat` or `find -maxdepth 1` call to one directory, and run no `du`,
no recursive `ls` or `find`, and no tree walk through the PowerShell tool.

## A walk outside the engine and outside a run

These rules hold on Windows (Git Bash) for a walk outside the engine, for example over a tree the
engine refuses as a target. Why: [anthropics/claude-code#101012](https://github.com/anthropics/claude-code/issues/101012).

- Bound every walk with `timeout <N>`, `<N>` in seconds and below the Bash tool call's `timeout`,
  which is in milliseconds.
- Start a background walk as `exec timeout <N> <command>`: `exec` replaces the shell with
  `timeout`, so no shell sits between the tool and the walk, and `timeout` kills the walk after
  `<N>` seconds.
- Run at most 2 walks at once, and never one over a tree another walk already covers.
- List a large folder with `command ls`, without `-F`. Git for Windows aliases `ls` to
  `ls -F --color=auto --show-control-chars`; `command` puts `ls` out of alias position.
- Size with `robocopy /L` only at `/MT:4` or lower. Under Git Bash, prefix the call with
  `MSYS2_ARG_CONV_EXCL='*'`, so path conversion leaves `/L` and `/MT:4` as switches.
- When done, list processes with `ps -W` and stop each leftover `du`, `ls`, `robocopy` or `find`
  walk you started by the WINPID it shows.

Sources, read 2026-12-04:
[git-for-windows aliases.sh](https://raw.githubusercontent.com/git-for-windows/build-extra/main/git-extra/aliases.sh)
(the `ls` alias);
[POSIX `command`](https://pubs.opengroup.org/onlinepubs/9799919799/utilities/command.html)
(its operand is not subject to alias substitution);
[POSIX Shell Command Language, `exec`](https://pubs.opengroup.org/onlinepubs/9799919799/utilities/V3_chap02.html)
(with a utility operand, `exec` shall not return to the shell);
[timeout(1)](https://man7.org/linux/man-pages/man1/timeout.1.html) (starts the command and kills
it if still running after the duration, in seconds by default);
[MSYS2 filesystem paths](https://www.msys2.org/docs/filesystem-paths/) (arguments that look like
Unix paths are converted; `MSYS2_ARG_CONV_EXCL='*'` excludes every argument);
[anthropics/claude-code#101012](https://github.com/anthropics/claude-code/issues/101012)
(`ps -W` lists the WINPID).
