---
bump: patch
---

### Changed

- New `merge.vouch-provenance-hold` switch (this repository sets false, the default) in `merge-holds.mjs` `HOLD_SWITCHES`, its schema and README: true makes the babysit gate refuse a person's vouch that a bot or App touched. The schema and README say the local babysit lane now reads `merge.diff-check.path-holds` and `high-path-floor`.
