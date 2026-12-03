---
bump: patch
---

### Fixed

- `work-resolve-issue` opens the pull request when a run's only required `not_done` items carry `"left_to_ci": true`: checks the sandbox could not run that the PR's CI runs and gates. `report-outcome.mjs` reads such an item as not blocking, so it no longer stops the run `required-undone`; a required item without `"left_to_ci": true` still does. `scripts/check-affected.sh` reports a missing `typos` as `CI only: typos` instead of a skip, so a lane run does not count it as undone.
