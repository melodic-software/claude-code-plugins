---
bump: patch
---

### Fixed

- `audit-permission-state`'s auto-mode entry diff and `audit-permission-grants` check P1 no longer report an interpreter rule fixed to a script path, such as `Bash(bash tools/repo-grep.sh *)` or `Bash(bash .claude/hooks/*.test.sh *)`, as dropped in auto mode. A Claude Code 2.1.335 auto-mode probe kept these rules. An interpreter followed by a wildcard, a flag (`Bash(bash -c *)`) or a path-free word (`Bash(python foo *)`) is still reported.
