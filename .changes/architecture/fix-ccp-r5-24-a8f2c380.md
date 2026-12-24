---
bump: patch
---

### Changed

- `/architecture:map-landscape` reads the owner from an origin remote with the same URL parser that recognizes GitHub remotes, so an scp-style remote with a colon later in its path keeps its owner.
