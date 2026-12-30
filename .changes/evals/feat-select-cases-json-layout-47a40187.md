---
bump: minor
---

### Changed

- `/evals:plugin-eval select` no longer asks for an eval run when an edit changes only the layout of a strict JSON file. Any other difference, a file with comments, and an added, deleted or renamed file still ask for the run.
