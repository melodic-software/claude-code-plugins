---
bump: minor
---

### Changed

- `/harness-config:audit-automation-gaps --implement` now makes each approved settings edit (a hook entry, a permission rule, an MCP toggle) through the bundled `update-config` skill when it resolves in the session, the same split `/harness-config:audit --fix` uses; skill, agent, script and `.mcp.json` files are still written directly. A `## Boundary` section points at `audit`'s.
