---
bump: patch
---

### Fixed

- The pre-commit format check formats the whole of an added line that a rule makes longer, such as an alias expanding: each rule then runs on its own with the range's end worked out again. The whitespace, alias and `!` operator rules repeat while they lengthen the line, up to 20 passes.
