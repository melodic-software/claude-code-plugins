# Owner-run commands

No guard asks for permission: a prompt nobody answers stalls the session, attended or not.
`block-dangerous-git` and `block-root-delete-target` block (exit 2), and the reason ends with the
command for the owner to run themselves, with the `!` prefix for a Bash command
(`! git reset --hard`) and in a PowerShell prompt for a PowerShell one. The reason tells the agent
not to retry another way, and that a fix the reason names is allowed. A refusal the guard
cannot place (a parse failure, a budget overrun, an unreadable decoder) ends with its fix
instead. A recursive delete of a filesystem root is blocked with no command handed over. A
command holding a character that can display differently from what runs is not repeated
either; the reason says so instead. That covers control, format, private-use, line and
paragraph separator characters, spaces other than U+0020, and the default-ignorable code
points. The category-based copies (`block-dangerous-git.mjs` and disk-hygiene's Python guard)
also withhold surrogates and unassigned code points. The shell copies match the other
characters as UTF-8 bytes, withhold unassigned code points only in the blocks they list, and
do not withhold surrogates. Which code points count as unassigned follows the Unicode version
of Python's `unicodedata` and of Node's ICU, so the two can differ when those versions differ;
the parity test pins U+0378 as unassigned in both. Lookalike letters and dashes are not
covered. `settings-write-ask` denies the settings edit and tells the agent to show the owner the
exact change to make.

- **Pointer:** what the `!` prefix runs and that it needs no approval:
  [interactive mode § Shell mode with `!` prefix](https://code.claude.com/docs/en/interactive-mode#shell-mode-with-prefix).
