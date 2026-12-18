---
bump: patch
---

### Fixed

- The observer no longer creates a `.work` folder where a session starts outside a Git repository, such as a drive root. Its running-retro ledger goes to `artifacts/running-retros/` in the plugin's data folder, where save-points already go. The live observer and the startup catch-up use the same folder.
