---
bump: patch
---

### Changed

- `/discovery:read-docs` routes a platform.claude.com page to the built-in `claude-platform` tools when they resolve in the session, keeping itself for raw-byte checks and marked silences, and routes plain Claude Code "how do I" questions with no citation need to the built-in `claude-code-guide` agent when it resolves.
