---
bump: patch
---

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-json.sh`, `hook-git.sh`, `hook-stdin.sh`, and `hook-telemetry.sh` shared modules in `hooks/desktop-notification.sh` (#20855). No runtime behavior change.
