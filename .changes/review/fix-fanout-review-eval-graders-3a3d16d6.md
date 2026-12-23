---
bump: patch
---

### Fixed

- `/review:fanout run-everything` tells every reviewer not to run tests, scripts or other code from the branch under review. The documentation reviewer had no such rule, and in at least two of five recorded reviews it ran the branch's own test suite.
