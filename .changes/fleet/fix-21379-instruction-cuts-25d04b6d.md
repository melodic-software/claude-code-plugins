---
bump: patch
---

### Fixed

- `/fleet:reach` waits for a receiver with one background command that ends when the receiver is idle or blocked, is no longer listed, or the hop fails, and reads a `-p` receiver's output when it is not listed.
