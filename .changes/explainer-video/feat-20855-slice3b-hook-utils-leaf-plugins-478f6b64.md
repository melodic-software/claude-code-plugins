---
bump: patch
---

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-output.sh`, `hook-json.sh`, and `hook-telemetry.sh` shared modules in `hooks/install-python-deps.sh` (#20855). No runtime behavior change.
