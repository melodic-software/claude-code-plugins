---
bump: minor
---

### Added

- `scripts/findings-artifact.mjs` derives finding ids and anchors, checks that each suppression entry hashes to its key, prints the findings spine in contract order and names rows out of place, and lists what moved between two spines. The skills use it instead of computing these by hand.
