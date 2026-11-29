---
bump: minor
---

### Added

- `permission-rule-check.sh` takes `--root <dir>` (or `--root=<dir>`) to scan a directory from anywhere; it wins over `$PERMISSION_HYGIENE_SCAN_ROOT`, which keeps working.

### Fixed

- `permission-rule-check.sh` no longer reports P5 on a bare MCP tool rule whose server name has a hyphen, such as `mcp__claude-code-remote__add_repo`.
- `permission-rule-check.sh` never walks `.git` directories, and at a git working tree's top level it skips git-ignored paths (scratch copies under `.work/`), counting them in the coverage block.
- `permission-plane-lint.sh` no longer reports C6-colonStar on a literal refspec colon: a `:` before `**` or after a space, as in `Bash(git push * :**)`.
- `audit-automation-gaps` stores a light-verification run's `unverified` verdicts, and its `findings-state.sh` calls pass the audited repository as `--root`, so the findings key follows that repository rather than the shell's working directory.
