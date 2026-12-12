---
bump: minor
---

### Changed

- `/firecrawl:firecrawl` now uses the CLI by default for every call, one page and one search included. The Firecrawl MCP tools are optional: a session that already has the server connected may use them for one page or one search, and a session with only the MCP server still uses them. `context/mcp-or-cli.md` no longer says to keep both, and states that a registered MCP server costs idle memory in every session, pointing at Claude Code's costs page.
