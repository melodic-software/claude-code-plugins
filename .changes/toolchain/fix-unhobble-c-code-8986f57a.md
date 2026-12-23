---
bump: patch
---

### Changed

- In the default `advisory` mode the turn-end result gate says nothing when no check or lint result is recorded. It still reports a recorded result that is not a pass, and `enforce` is unchanged.
