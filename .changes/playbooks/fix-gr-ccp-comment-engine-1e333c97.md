---
bump: patch
---

### Changed

- `repo-sweep` no longer tells the dead-code step to mark notes with `remove-comments-ignore`, which the
  comment lint stopped reading. A note now links to what reaches the code.
