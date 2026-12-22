---
bump: patch
---

### Changed

- `drift-audit` and `registry-audit` fetch pages on the `retrieval` role (Sonnet by default) instead of `worker`, as the discovery sweep already does. A copy that fails its byte count or hash is still marked unread.

### Fixed

- `/multi-agent:audit-defaults repo` now names every area whose reader returned nothing usable as not audited, in `unauditedAreas`, and reports files a reader could not open. Before, a failed read looked like a clean area.
