---
bump: patch
---

### Fixed

- **The README says the format hook reads only the file path from its payload.** Its "Pre-existing drift is rewritten whole" item described a batch payload; the hook reads the file path and never the pre-edit content.
