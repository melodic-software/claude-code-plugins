---
bump: patch
---

### Fixed

- `/testing:audit` now handles a request to delete or fix tests near the top of its instructions: it changes no file, does not ask which tests to delete, gives one assertion per finding that would make the test able to fail, and names `/testing:write` and `/testing:cleanup`.
