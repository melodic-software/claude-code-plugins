---
bump: patch
---

### Added

- `transcript_sources.py --help` shows the format of the transcript sources file. The collector's code
  changes with it, so the next `/session-flow:audit-sessions` run reads every stored session again, once.
- `publish.py --help` states when it exits 2.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries.
