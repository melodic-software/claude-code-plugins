---
bump: patch
---

### Changed

- `write-for-agents` routes a repository with no CLAUDE.md or AGENTS.md, or a CLAUDE.md from scratch, to the built-in `/init` command when it resolves in the session, then trims what `/init` wrote; its description and a new `## Boundary` section carry the route, with records in `reference/native-init.md`.
