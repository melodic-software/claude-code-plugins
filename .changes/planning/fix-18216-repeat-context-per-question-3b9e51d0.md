---
bump: patch
---

### Fixed

- `/planning:interview` reads each question alone before a round goes out and copies into its Context every definition and today's-state line it relies on from another question, with or without Bash (#18216).
