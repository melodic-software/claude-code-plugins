---
bump: patch
---

### Fixed

- `/harness-config:audit-permission-grants` no longer reports an MCP tool-glob allow rule such as `mcp__github__get_*` or `mcp__srv__*` as a malformed P5 rule. The permissions docs accept a tool glob after a literal `mcp__<server>__` prefix. Rules with a globbed server segment (`mcp__*`, `mcp__a*__b`) are still P5.
