---
bump: patch
---

### Fixed

- The README says the hook reads only the file path from its payload, never the pre-edit content, which is why a file that already drifted is formatted in full.
