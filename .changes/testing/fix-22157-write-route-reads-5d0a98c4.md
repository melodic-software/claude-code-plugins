---
bump: patch
---

### Fixed

- `write` reads the context file of every Step 0 row that matches the task before Step 1, with `write.md` first when the row says so, so property, fuzz and placement guidance loads whenever its row applies.
