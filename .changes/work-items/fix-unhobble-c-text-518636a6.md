---
bump: minor
---

### Changed

- `/work-items:triage` states the lines of its triage comment itself: size, complexity, uncertainty, flags, blockers, cost and the claims it checked.
- `/work-items:morning-brief` keeps the script's internals in `reference/section-sources.md`, so a normal run reads about 6 KB less.

### Removed

- The `--issue <n> --ci` mode of `/work-items:work` and `/work-items:triage`, with `check-ci-verdict.mjs` and its schema. The CI lanes that used it were deleted; the lanes that replaced them have their own prompts.
