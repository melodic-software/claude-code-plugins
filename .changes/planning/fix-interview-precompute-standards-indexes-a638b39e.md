---
bump: patch
---

### Fixed

- `/planning:interview` reads the org standards and guidance indexes as the skill loads (`## Pre-computed context`), from the reader's cache only, so loading never waits on the network; its survey reads both printed indexes first in every session, and runs the full reader call when the cache has no copy. The reads no longer wait on the engineering classification that comes after the survey. The skill pre-approves just those reader commands in `allowed-tools`, so loading it never stops on a permission prompt.
- `scripts/org-standards.sh dir|index|guidance --cached` reads only the cached org checkout, never fetching it; with no cached copy it exits 4 and says to run without `--cached`.
