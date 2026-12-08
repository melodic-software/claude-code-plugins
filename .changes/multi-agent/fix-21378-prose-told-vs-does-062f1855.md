---
bump: patch
---

### Fixed

- The route skill passes each board's `parsed_file` to `board-reader`, which reads it first instead of guessing a sidecar path.
