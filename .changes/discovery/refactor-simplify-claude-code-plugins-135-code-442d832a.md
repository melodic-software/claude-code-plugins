---
bump: patch
---

### Changed

- The shared settings reader `config-cascade.mjs` is simpler. Behavior is unchanged.
- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.
- Fetching upstream docs pages starts fewer processes and reads the page index once per run. The results are unchanged.
- Reading a docs page through `docs-raw.sh` no longer starts the Claude CLI, and reading single sections skips a settings lookup.
