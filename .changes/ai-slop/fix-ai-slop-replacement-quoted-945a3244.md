---
bump: patch
---

### Fixed

- **The `audit-fix-personal-writing-proposes` eval accepts a quoted replacement after a proposal word.** Its `offers-replacement-text` grader now passes a proposal that quotes the shortened text, such as `change "in order to feel" to "to feel"` or `the proposal uses "to feel my teeth again"`, which it used to mark as a miss.
