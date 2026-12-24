---
bump: patch
---

### Changed

- Reading the program name from a command that starts with a very long word takes time in proportion to its length. The convention pattern resolver shares one lookup and one error exit, with the same results and messages.
