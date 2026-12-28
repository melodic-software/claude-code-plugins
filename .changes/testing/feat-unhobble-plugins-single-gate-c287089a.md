---
bump: minor
---

### Changed

- Default `fix-until-green.js` `finalVerify` to `false` under `standard`/`light`/`off` (skipping redundant command re-execution while preserving cumulative-diff weakening review and base re-run; keep `finalVerify: true` for `strict`).
- Scope `write` hollow-out runs strictly to Red-skipped cycles and remove the echoed prose `[ ]` checklist.
