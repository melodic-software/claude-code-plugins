---
bump: patch
---

### Changed

- The eval scripts now agree on what they read. `calibrate-judge` finds the same cases as `validate-cases` and reads a `case.yaml` that opens with `---`. `convert-evals-json` recognizes the same commands that a skill runs at load as `validate-cases`, including a fenced one, when it decides to grant Bash. Four scripts no longer end in a traceback: `validate-cases` reports a case file that is not UTF-8 and `audit-suite` reads it as empty, the long-task `compare.py` reports a row without `prompt_id` or `rep`, and `noise-report` skips a `graders` value that is not a list. `select-cases` counts a changed line that starts with dashes, runs on Python 3.8 and 3.9 again, and `audit-suite --counter legacy_sets` is much faster.
