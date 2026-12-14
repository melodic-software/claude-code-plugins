---
bump: minor
---

### Added

- **`datamuse.sh` reads `DATAMUSE_API_KEY` and has an exit-code contract.** The key is optional, read from the environment only, and never printed, logged or passed as an argument. From 2027-02-01, when Datamuse requires a key, a missing key exits 3. A failed request or unparsable reply exits 4. Both print one line to stderr. The syllable row of the line-emission rubric and the other Datamuse callers fall back to a hand count labeled with the reason and never block.
