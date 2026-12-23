---
bump: patch
---

### Changed

- Internal cleanup of the hooks module: a repeated snapshot check within five minutes no longer reads the snapshot file, and operator mode asks for the open surfaces once per prompt or tool result. Output is unchanged.
