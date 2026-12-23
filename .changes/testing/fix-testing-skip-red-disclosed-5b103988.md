---
bump: minor
---

### Changed

- `/testing:write` does as you ask when you tell it to skip the failing-test run. It patches, adds the tests, and ends with a `Red run: skipped` line: the new tests were never seen failing on the old code, how many fail with the function stubbed out (or why that could not be run), and an offer to run them on the old code. Before, the skill told Claude to do the red run anyway. A fix that only looks obvious still gets its red run.
