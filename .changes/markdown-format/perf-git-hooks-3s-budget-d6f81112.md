---
bump: minor
---

### Changed

- The pre-commit `format` entry now also blocks on a finding `markdownlint-cli2 --fix` leaves on a line the commit adds, reported at its line in the file as committed, from the same run that fixed the file. The separate pre-commit `lint` entry is gone, so a commit runs `markdownlint-cli2` once; the `lint` script stays for the end-of-turn row and manual runs. The `format` entry now prints the trust-gate line for an unapproved code-capable config.
- The remote `markdown-format-remote-format` job runs only when the commit stages a `.md` or `.mdc` file.
- `git config checks.markdown-format.lint.declined true` still turns the lint check off: the `format` entry then formats and reports nothing. A remote install that skipped the `markdown-format-remote-lint` job in `lefthook-local.yml` sets that key instead, since the job no longer exists.
- The `lint` script is now `git-hooks/markdown-lint.sh`, so the copy the `format` entry installs beside itself no longer shares a path with the retired `lint` entry's copy.
