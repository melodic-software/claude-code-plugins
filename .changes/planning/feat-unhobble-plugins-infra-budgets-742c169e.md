---
bump: patch
---

### Changed

- Add a zero-fork bash pre-filter in `planning/hooks/hooks.json` before `own-folder-gate.mjs`, switch `plan-reviewer` and `upload-reader` to `model: inherit`, and raise `upload-reader` `maxTurns` from `6` to `12`.
