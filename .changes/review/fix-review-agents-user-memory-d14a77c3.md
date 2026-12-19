---
bump: minor
---

### Changed

- The six review agents with persistent memory (`architecture-guardian`, `ci-log-auditor`, `code-reviewer`, `doc-drift-detector`, `ecosystem-specialist`, `security-reviewer`) now keep it in user scope (`memory: user`, under `~/.claude/agent-memory/review-<agent>/`) instead of the repository-local `.claude/agent-memory-local/`, so their memory survives worktree removal and never lands in a consumer repository. The memory is shared across projects, so each agent names the repository in a project-specific entry. The memory write gate now confines their writes to that directory under `CLAUDE_CONFIG_DIR` (when set) or `~/.claude`. Memory kept under `.claude/agent-memory-local/` is no longer read.

### Fixed

- The memory write gate now denies a `code-reviewer` or `security-reviewer` findings path under any `.claude` directory, so a findings file cannot land where Claude Code loads rules or commands.
