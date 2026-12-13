---
bump: minor
---

### Added

- `shfmt_parse_timeout_seconds` option: how long the Bash guards wait for shfmt to read one command before they refuse the call. Default 5 s; left unset on Windows, 15 s, where slow shfmt starts had refused ordinary commands at 5 s. A value over 15 counts as 15. A refused command's parse and the two re-reads that name its cause share this one bound.

### Changed

- A refusal for an unescaped `find` group now says to escape the grouping parentheses as `\(` and `\)` instead of calling it a zsh construct when the `(` shfmt stops at belongs to a `find` command, and a refusal for an unclosed quote names the usual cause: an apostrophe inside single quotes or a backtick inside double quotes.
- The block-foreground-wait and block-pr-poller rows, whose hook timeout is 10 s, hold the parse bound at 6 s (`run-guards.sh --parse-timeout-cap`), so a slow parse is refused by the guard instead of timing the hook out and letting the call through.
