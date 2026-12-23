---
bump: patch
---

### Changed

- The `extract-ssot` orchestrated mode reads the two rate-limit rules that bind only a paused run (the Monitor and the account switch) from `paused-wait.md`, while paused, instead of loading them on every run.
