---
bump: patch
---

### Changed

- The GitHub adapter's waiting rule polls a run at 90 s or longer (`gh run watch <id> --exit-status -i 90`), the floor guardrails' block-pr-poller enforces.
