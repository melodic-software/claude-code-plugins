---
bump: patch
---

### Fixed

- `/session-flow:audit-friction` reads a `Needs you` line that says "No decision is waiting on you" as an empty section when the sentence ends there or goes on with status after a comma, parenthesis or dash, as in "No decision is waiting on you, CI is still running on PR 5". A line that goes on to a step or a contrast, such as "No decision is waiting on you, but the PR 5 merge is yours after CI", still counts as a hand-off.
