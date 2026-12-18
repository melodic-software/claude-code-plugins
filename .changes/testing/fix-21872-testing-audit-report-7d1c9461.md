---
bump: patch
---

### Fixed

- `/testing:audit` now names each finding's rule id and threshold in its reply, and answers a request to delete or fix the tests by changing no file, proposing an assertion per finding, and naming `/testing:write` to author it and `/testing:cleanup` to rewrite or, with the user's yes per test, delete the test.
