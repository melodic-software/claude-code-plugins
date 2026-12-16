---
bump: minor
---

### Added

- **`datamuse.sh` reads `DATAMUSE_API_KEY` and has an exit-code contract.** The key is optional, read from the environment only, and never printed, logged or passed as an argument. From 2027-02-01, when Datamuse requires a key, a missing key exits 3. A failed request or unparsable reply exits 4. Both print one line to stderr. The syllable row of the line-emission rubric and the other Datamuse callers fall back to a hand count labeled with the reason and never block.

### Fixed

- **`datamuse.sh` sends only the word it was given.** The word is percent-encoded, so `&`, `#` and braces stay in it instead of adding query parameters or curl URL globs, and a `LIMIT` that is not a whole number is a usage error (exit 1). An unknown mode now exits 1 before the key and tool checks, and a key is never printed under `bash -x`.
