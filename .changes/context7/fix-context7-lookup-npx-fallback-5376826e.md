---
bump: patch
---

### Fixed

- `lookup`: with no global `ctx7` and no MCP server, it runs each command through `npx ctx7@latest` instead of skipping Context7, and it tells the user when it left a credential out of a query.
