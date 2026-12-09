---
bump: patch
---

### Fixed

- The PowerShell SDK install command that `audit` and `setup` print now pastes and runs cleanly: its lint marker is a trailing PowerShell `#` comment instead of an HTML comment, which PowerShell rejected at `<`.
