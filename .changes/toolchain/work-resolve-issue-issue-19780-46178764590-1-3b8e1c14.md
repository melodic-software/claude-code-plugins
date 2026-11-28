---
bump: minor
---

### Changed

- `ratchet`: the vendored `suppression-scan.py` now counts a directive (a comment directive, a C# `#pragma` or a C# or Java attribute) as justified when the comment lines directly above it give a reason and its own line gives none. A C# or Java documentation comment (`///`, or a `/** ... */` block) never counts as that reason. A `suppression-scan.py --count` baseline frozen before this change can read fewer `unjustified` suppressions afterwards. Large scans also run faster, with the same counts for the same tree.
