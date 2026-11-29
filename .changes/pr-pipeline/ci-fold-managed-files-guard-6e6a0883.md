---
bump: patch
---

### Changed

- The managed-files guard runs in the required `check-plugins` job right after its checkout, before any repository code; the `check-managed-files` job is gone.
