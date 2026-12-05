---
bump: patch
---

### Fixed

- `/implementation:implement`'s completion reply gives the calls it made (**Choices made**, each with its reason) and the decisions still open for the user (**Open decisions**, each with a recommendation, or `No open decisions.`) as two separately labeled parts, so a choice already made is no longer listed among the user's open decisions.
