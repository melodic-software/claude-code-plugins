---
bump: patch
---

### Fixed

- `/planning:interview` fetches the org standards and guidance indexes as the skill loads when its cache has no copy, so the survey reads them without a separate fetch step it could skip.
