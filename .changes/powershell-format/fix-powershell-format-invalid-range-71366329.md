---
bump: patch
---

### Fixed

- The pre-commit format check no longer refuses a commit with "Invalid Range" when a formatting rule makes the last of the changed lines shorter, such as an indented line added at the top level or a line that ends in a semicolon.
