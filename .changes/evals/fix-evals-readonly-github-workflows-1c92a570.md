---
bump: patch
---

### Fixed

- `run-validity.py` no longer fails `session started` on a read-only refusal under `.github/workflows` in the workspace: the eval sandbox refuses that path while the same run's Bash commits, so the workspace was writable ([#19645](https://github.com/melodic-software/claude-code-plugins/issues/19645)).
