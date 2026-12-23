---
bump: patch
---

### Fixed

- `/review:fanout run-everything` tells every reviewer not to run tests, scripts or other code from the branch under review. The documentation reviewer had no such rule, and in two of five recorded reviews it reported running the branch's own tests.
- The `/review:fanout` report again names where each setting came from, for example `fanout_diversity: lens (default)`.
