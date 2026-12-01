---
bump: patch
---

### Fixed

- `reliability` counts only `Application Error` and `Application Hang` records toward its repeat-crash WARN. Before this, a bulk install or update (MsiInstaller, WindowsUpdateClient records) read as an application crashing 5 or more times.
- `browser-extensions` no longer flags Edge extensions from the Edge Add-ons store, or from the Chrome Web Store through Edge's "allow extensions from other stores", as "not from the web store". Edge records `from_webstore` false for both; the manifest update URL now decides.
