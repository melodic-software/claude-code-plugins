---
bump: patch
---

### Changed

- The `Bash` docs-fetcher gate row now runs a bash front check and starts `node` only for a payload that names a fetcher agent, so other `Bash` calls start no `node`.
