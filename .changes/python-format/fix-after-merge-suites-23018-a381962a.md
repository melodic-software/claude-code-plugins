---
bump: patch
---

### Fixed

- **`setup check`**: in a repository without a Ruff config, the skill now tells Claude to say which config turns formatting on and to leave adding it to you, without offering to write one. If you have already asked for a config, `apply` can still create it.
