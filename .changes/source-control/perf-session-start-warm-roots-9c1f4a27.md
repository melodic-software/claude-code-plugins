---
bump: patch
---

### Changed

- The `session-end-release-claims` roots cache is built in the background at session start and on a working-directory change, so the exit finds it current and stays inside the 1.5 s SessionEnd budget after a git config change between sessions or a day-old cache; only a config change during the session leaves the exit to rebuild it.
