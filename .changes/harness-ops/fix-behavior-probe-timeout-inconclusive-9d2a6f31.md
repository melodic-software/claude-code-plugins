---
bump: patch
---

### Fixed

- **A probe killed at its timeout reads `inconclusive`.** The live runner records the timeout in the saved stream, so the run and a later `rejudge` both report it as inconclusive instead of judging the cut-short output, where a `transcript-grep` case read `fail`.
