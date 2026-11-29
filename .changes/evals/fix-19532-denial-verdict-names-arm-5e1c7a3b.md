---
bump: patch
---

### Fixed

- `run-validity.py` names each counted permission denial's arm on the verdict line (`with-arm Glob ...`), so a CI run, which keeps only that line, records which arm made the refused call, as the counted-denials record asks.
