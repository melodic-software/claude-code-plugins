---
bump: patch
---

### Fixed

- Harden the `babysit_merge_holds_cli.py` worker lifecycle (bounded reply
  timeout, `stderr=DEVNULL`), catch `PolicyReadError` in `cost_decision`,
  register `plugins/source-control/lib/merge-holds.mjs` in the hold floor and
  `carry-refuses.json`, and add the `review-lanes` eval contract check
  (Refs `#22834`).
