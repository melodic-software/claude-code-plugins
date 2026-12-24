---
bump: patch
---

### Changed

- The unattended template writes its progress lines through `Write-Information`, and a verbose message says when the console encoding could not be set or the transcript could not be stopped. The lines you see stay the same.
