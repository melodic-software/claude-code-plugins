---
bump: patch
---

### Changed

- The README now says that a path key in the team file is also dropped when it names the repository root or holds a segment that starts with a dot. The detect script shares its plugin and MCP list reader with `user-interface`; its output is the same.
- `/user-experience:setup` now reports a FAIL, and `apply` writes nothing, when the repository declined a convention home or no home applies. Before, `apply` could write a team file that every skill then ignored.
- `/user-experience:setup apply` refuses the repository root and a path with a segment that starts with a dot, because every read drops such a value.
