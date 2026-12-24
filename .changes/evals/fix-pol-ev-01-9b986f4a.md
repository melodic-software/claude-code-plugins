---
bump: minor
---

### Changed

- `plugin-eval select` lists a case under `affected-no-run` when only its deterministic graders changed and their recorded must-pass and must-fail samples show the old grader wrong and the new one right; any doubt keeps the run.
- `/evals:validate` no longer runs the `preload` scripts of a project's `bunfig.toml` when it checks patterns under `bun`.
