---
bump: patch
---

### Changed

- `glob-tools.sh` adds up the expanded bytes of all brace patterns in a rule's `paths:` list against the 4 MiB budget, as it does for the pattern count.
