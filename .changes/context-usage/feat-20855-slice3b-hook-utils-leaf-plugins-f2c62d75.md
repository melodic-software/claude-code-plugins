---
bump: patch
---

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-json.sh` and `hook-telemetry.sh` shared modules in `hooks/post-compact-mark.sh` (#20855). No runtime behavior change.
