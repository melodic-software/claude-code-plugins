---
bump: patch
---

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-json.sh`, `hook-stdin.sh`, `hook-telemetry.sh`, and `hook-output.sh` shared modules in `hooks/hook-failure-audit.sh` (#20855). No runtime behavior change.
