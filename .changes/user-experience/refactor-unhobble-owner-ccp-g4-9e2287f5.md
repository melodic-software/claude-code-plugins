---
bump: patch
---

### Changed

- `user-experience:evaluator` sets no `maxTurns`: it covers every heuristic, step or row of the method and names any part it did not reach, instead of budgeting against a turn cap it cannot observe.
