---
bump: patch
---

### Fixed

- `audit`: a request to clean up branches or worktrees across repositories now gets the report and a pointer to `/repo-fleet-hygiene:apply`, instead of deletions run by hand after the report. Branches the plan leaves out for lack of GitHub evidence are named as not verified.
