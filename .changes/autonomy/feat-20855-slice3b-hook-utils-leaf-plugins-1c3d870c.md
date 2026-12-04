---
bump: patch
---

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-git.sh`, `hook-json.sh`, `hook-output.sh`, `hook-stdin.sh`, and `hook-telemetry.sh` shared modules in `hooks/lane-stop-gate.sh` (#20855). No runtime behavior change.
