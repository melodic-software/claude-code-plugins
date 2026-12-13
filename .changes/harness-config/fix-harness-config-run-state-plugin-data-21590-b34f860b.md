---
bump: patch
---

### Fixed

- **`audit-pass`: `run-state.sh` says which directory `--plugin-data` expects.** The usage text and the `lease acquire` refusal now state that `--plugin-data` is the calling component's data directory (for example `<plugin data>/audit-instructions`), not the plugin-data root. When `--run-dir` sits under `<plugin-data>/<component>/runs/`, the refusal names the `--plugin-data <plugin-data>/<component>` value to pass instead.
