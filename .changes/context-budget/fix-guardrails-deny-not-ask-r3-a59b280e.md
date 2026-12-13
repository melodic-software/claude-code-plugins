---
bump: patch
---

### Fixed

- `audit` again says the settings-write checkpoint is not a guarantee: `disableAllHooks` turns it off, and it lets the write through if the hook itself fails.
