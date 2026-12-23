---
bump: patch
---

### Changed

- Updated `/songwriting:suno` and `/songwriting:setup` MCP connection and sign-in instructions to point at direct native HTTP registration (`claude mcp add --transport http --scope user suno https://api.suno.com/mcp`, `codex mcp add suno --url https://api.suno.com/mcp`, or `https://api.suno.com/mcp` directly) and OAuth via `/mcp`, replacing references to the retired `suno` plugin.
