---
bump: patch
---

### Changed

- `audit-performance`'s known-performance-issues reference adds Claude Code 2.1.336 as a version suspect for slow-`git status` waits (subagents, `/clear`, worktree exit), slow HTTP MCP tool lists, freezes on very large edits, and tool results kept in memory after `/clear` or compaction. It also notes the pre-2.1.336 `/clear` caveat for resumed mega-sessions and the Windows Desktop junction memory loop, and moves the table's As-of date to 2026-12-11.
