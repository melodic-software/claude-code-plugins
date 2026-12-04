---
bump: patch
---

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-json.sh`, `hook-stdin.sh`, and `hook-telemetry.sh` shared modules in `hooks/record-rate-limit-stop.sh` (#20855). No runtime behavior change.
