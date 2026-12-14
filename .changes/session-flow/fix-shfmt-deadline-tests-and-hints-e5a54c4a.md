---
bump: patch
---

### Fixed

- `/session-flow:audit-friction` reads a `Needs you` line that says "No decision is waiting on you" as an empty section only when the sentence ends there. A line that goes on, such as "No decision is waiting on you, but the PR 5 merge is yours after CI", still counts as a hand-off.
