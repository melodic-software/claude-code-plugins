---
bump: patch
---

### Fixed

- The result files of `resume_eval.py report` name the model, the judge and the Claude Code version of their runs, and the reader's model when it is another one, so `noise-report.py --baseline` can compare them.
