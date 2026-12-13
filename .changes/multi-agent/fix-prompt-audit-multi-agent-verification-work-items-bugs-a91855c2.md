---
bump: patch
---

### Fixed

- **`route` passes the fan-out model and effort to each board reader.** The `vendors` step dispatches one `multi-agent:board-reader` per board, and that agent's `model: inherit` expects the route skill to pass the values. The step now passes `roles.worker.fanout`'s `model` and `effort` from `<tmp-dir>/settings.json` and omits `model` when `omit_model` is true, so the readers no longer inherit a frontier session model the fan-out guard exists to avoid.
