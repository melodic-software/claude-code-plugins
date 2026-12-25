---
bump: minor
---

### Changed

- A guard lets a command pass that it cannot read, with one notice to the model. Before, it refused every such command. It still refuses when the text names a guarded action (such as `git push --force`, `git reset --hard`, `--no-verify`, `gh pr merge` or a hold label removal), a write to a git hooks folder, or a recursive delete of a target that is not a plain path below the working directory. This covers a command that shfmt cannot parse, PowerShell that the git guards cannot tokenize, inline interpreter code that only reads a git hooks folder, a git config key named by an expansion, and a `gh pr` subcommand built by an expansion. A command that is disguised on purpose gets through. A missing shfmt still refuses the call.
