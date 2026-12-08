---
bump: patch
---

### Fixed

- `/improvement:find` in unattended runs falls back to the inline report when a permission rule or sandbox refuses a read or write under the plugin data directory, not only when the variable is unset.
