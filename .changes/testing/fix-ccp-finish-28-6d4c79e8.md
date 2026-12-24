---
bump: patch
---

### Changed

- `/testing:setup apply` keeps every `testing.yaml` key that no flag sets, including `verification`; `/testing:audit`, `/testing:check-visual-parity` and `/testing:setup check` read the convention home the repository binds; Playwright `retries` values that call a function print in full; and `fix-until-green` accepts an absolute path for a file it needs inside the repository.
