---
bump: patch
---

### Fixed

- `lookup`: when it falls back to `npx`, it tells the user that `npx` downloads the CLI.
- `setup`: when neither the CLI nor the MCP server is present, the check says lookups can still run through `npx`, which is slower.
