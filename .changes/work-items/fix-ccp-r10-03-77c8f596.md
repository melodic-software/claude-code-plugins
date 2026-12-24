---
bump: patch
---

### Changed

- A local page server keeps reading what the browser or command still sends for up to 2 seconds before it closes a connection, so a refused request shows its error answer instead of a connection reset.
