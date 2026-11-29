---
bump: patch
---

### Fixed

- `/planning:interview` runs the org standards and guidance index reads as the skill loads (`## Pre-computed context`), and its survey reads both printed indexes first in every session, so the reads no longer wait on the engineering classification that comes after the survey. The skill pre-approves just those two reader commands in `allowed-tools`, so loading it never stops on a permission prompt.
