---
bump: patch
---

### Changed

- The credential-read guard covers `.env.<mode>.local` files read by an interpreter, the delete guard checks `cmd /c del` and `cmd /c erase` inside interpreter code and `parallel` arguments, and the git guards keep an outer `--git-dir` through nested shell aliases.
