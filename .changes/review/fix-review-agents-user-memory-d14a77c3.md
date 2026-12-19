---
bump: minor
---

### Changed

- The six review agents with persistent memory (`architecture-guardian`, `ci-log-auditor`, `code-reviewer`, `doc-drift-detector`, `ecosystem-specialist`, `security-reviewer`) now keep it in user scope (`memory: user`, under `~/.claude/agent-memory/review-<agent>/<repo-id>/`) instead of the repository-local `.claude/agent-memory-local/`, so their memory survives worktree removal and never lands in a consumer repository. The memory write gate enforces the per-repository `<repo-id>` partition derived from `git rev-parse --path-format=absolute --git-common-dir` under `CLAUDE_CONFIG_DIR` (when set) or `~/.claude`, sharing one partition across worktrees of the same repository while denying writes to the unpartitioned root, other repositories' partitions, or outside a git repository. Memory kept under `.claude/agent-memory-local/` is no longer read.

### Fixed

- The memory write gate now denies a `code-reviewer` or `security-reviewer` findings path under `.claude` config directories (`rules`, `commands`, `agents`, `skills`, `hooks`, `settings*`, nested `.claude` inside a worktree, or under `CLAUDE_CONFIG_DIR` / `~/.claude`) while allowing findings paths inside Claude Code worktrees (`<repo>/.claude/worktrees/<name>/...`).
