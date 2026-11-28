---
bump: patch
---

### Fixed

- `/harness-ops:machine-profile` recorded no binary facts. Discovery now reads the prerequisites table by its header, refuses a table without one, skips `env` and `mcp` rows, and keeps the worst status of an id several plugins declare.
