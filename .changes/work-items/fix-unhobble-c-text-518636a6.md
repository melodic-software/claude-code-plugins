---
bump: minor
---

### Changed

- `/work-items:triage` states the lines of its triage comment itself: size, complexity, uncertainty, flags, blockers, cost and the claims it checked.
- Skills no longer load every file the tracker reference links to before starting.
- `/work-items:morning-brief` keeps the script's internals in `reference/section-sources.md`.
- The two rate-limit rules that bind only a paused lane moved to `paused-wait.md`, read while paused.

### Removed

- The `--issue <n> --ci` mode of `/work-items:work` and `/work-items:triage`, with `check-ci-verdict.mjs` and its schema. The CI lanes that used it were deleted; the lanes that replaced them have their own prompts.
