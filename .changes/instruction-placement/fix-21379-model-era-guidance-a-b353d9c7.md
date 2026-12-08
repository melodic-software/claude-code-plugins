---
bump: patch
---

### Fixed

- The `verify-load.sh` probe session offers only the Read tool, loads no MCP servers, and refuses any tool call outside its allow list, so its read-only promise no longer rests on the prompt alone.
