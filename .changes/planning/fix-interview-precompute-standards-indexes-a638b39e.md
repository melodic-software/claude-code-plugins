---
bump: patch
---

### Fixed

- `/planning:interview` reads the org standards and guidance indexes as the skill loads (`## Pre-computed context`), from the reader's cache only, so loading never waits on the network; its survey reads both printed indexes first in every session, and runs the full reader call when the cache has no fresh copy. The reads no longer wait on the engineering classification that comes after the survey. The skill pre-approves just those reader commands in `allowed-tools`, so loading it never stops on a permission prompt.
- `scripts/org-standards.sh dir|index|guidance --cached` prints the cached org checkout while it is within the refresh TTL and never fetches; with no cached copy, or one past the TTL, it exits 4 and says to run without `--cached`.
- `/planning:plan` and `/planning:setup` compare an index's `standards-contract` version on major.minor only (standards contract 2.0.1), so an index whose version differs only in the patch is no longer reported as needing migration.
