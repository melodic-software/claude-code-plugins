---
bump: patch
---

### Fixed

- `/docs-hygiene:audit-encapsulation` now scans every text file that `git ls-files` lists, tracked or untracked but not ignored, in place of a fixed set of directories and root files. It now reports skill cites in folders such as `tools/`, `modules/` and `runbooks/`, and in root config files such as `.markdownlint-cli2.jsonc`. It still skips `node_modules/`, `.claude/worktrees/` and, unless you pass `--include-skills`, `.claude/skills/`. Outside a git repository it walks the working directory.
