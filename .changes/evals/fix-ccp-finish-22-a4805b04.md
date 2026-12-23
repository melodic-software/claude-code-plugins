---
bump: patch
---

### Changed

- The eval scripts now agree on what they read. `calibrate-judge` finds the same cases as `validate-cases` and reads a `case.yaml` that opens with `---`. `convert-evals-json` grants Bash only for a command the skill runs at load, including a fenced one. `audit-suite`, `validate-cases`, `noise-report` and the long-task `compare.py` report a file they cannot read instead of ending in a traceback. `select-cases` counts a changed line that starts with dashes, runs on Python 3.8 and 3.9 again, and `audit-suite --counter legacy_sets` is much faster.
