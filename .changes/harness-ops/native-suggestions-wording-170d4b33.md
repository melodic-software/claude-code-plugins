---
bump: patch
---

### Fixed

- `audit-install-state`, `audit-performance` and `audit-skill-visibility` read `native_suggestions` from `<home>/harness-ops.yaml` and `<home>/harness-ops.local.yaml` in the bound convention home, skipping both files when the repository declines one, as `registry_dir` does; a `native_suggestions` value other than `on` or `off` now falls back to a valid higher layer, otherwise `on`, never to a lower layer's value.
