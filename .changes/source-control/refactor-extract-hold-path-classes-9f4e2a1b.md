---
bump: patch
---

### Changed

- Extracted the generated `HOLD_PATH_CLASSES` table from `merge-holds.mjs` into sibling `hold-path-classes.json` (synced between `.github/scripts/pr-merge/` and `plugins/source-control/lib/`), tightening the `merge-holds.mjs` line-count ratchets and unblocking `diff_risk.py` modularization.
