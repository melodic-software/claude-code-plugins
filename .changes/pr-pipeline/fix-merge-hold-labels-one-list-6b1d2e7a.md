---
bump: patch
---

### Fixed

- The arm (enable-auto-merge) holds on the tracker binding's `config.merge_hold_labels`, and pr-merge passes them to the babysit prefilter. `lib/merge-hold-labels.json` is the one hand-written list of built-in hold labels; `scripts/sync-hold-floor.py` writes it into merge-holds.mjs and babysit_merge_policy.py.
