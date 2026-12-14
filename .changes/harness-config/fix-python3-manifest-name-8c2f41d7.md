---
bump: patch
---

### Fixed

- **`prerequisites.json`: the python3 entry detects only `python3`.** `audit-pass` and the restatement scan of `audit-instructions` call that name, so a machine with only `python` or `py` is now reported missing. The message names what stops and what still runs.
