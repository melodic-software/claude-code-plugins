---
bump: patch
---

### Fixed

- A `SOURCE_CONTROL_GH` that names a missing or non-executable command no longer breaks the scripts that source `lib/gh.sh`: they warn once on stderr and run the `gh` on PATH.
