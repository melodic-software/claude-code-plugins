---
bump: patch
---

### Changed

- The interview page's storage and question-state code moved out of the page server module, so the exporters no longer load the HTTP server. Page files, the HTTP API and command output are unchanged.
