---
bump: minor
---

### Added

- `scripts/check-rule-globs.sh` and the `glob-check` git pre-commit entry (wired into `git-hooks/entries.json` and `git-hooks/lefthook-remote.yml`) fail a commit or pull request that introduces an invalid `.claude/rules/` `paths:` glob (`zero-match`, `bad-bracket`, or `over-budget`) while allowing pre-existing invalid globs on the base branch to pass. Commits without deleted or renamed tracked files or `.claude/rules/` changes exit 0 without invoking `glob-tools.sh`.
- `scripts/glob-tools.sh` accepts `--tracked-file <path>` to validate rule globs against an explicit tracked-file list without checking out a full worktree, and resolves `discover.sh` both in `scripts/lib/` and beside installed git-hook copies.
