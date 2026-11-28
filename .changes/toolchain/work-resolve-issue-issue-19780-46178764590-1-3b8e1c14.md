---
bump: minor
---

### Changed

- `ratchet`: the vendored `suppression-scan.py` now counts a comment directive as justified when the comment lines directly above it give a reason and its own line gives none. A `suppression-scan.py --count` baseline frozen before this change can read fewer `unjustified` suppressions afterwards. Large scans also run faster, with the same counts for the same tree.
