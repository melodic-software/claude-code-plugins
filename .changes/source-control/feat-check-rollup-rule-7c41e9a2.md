---
bump: patch
---

### Added

- `lib/check-rollup.jq`: one rule for which result stands for each check on a commit (gh's `pass`, `fail`, `pending`, `skipping` and `cancel` buckets; runs keyed by name, workflow, event and app, the last-created (highest id) winning; a context's last-created status winning), for the monitor, babysit and the merge guard to share.
- `lib/gh-reads-checks.sh commit-checks OWNER/REPO SHA`: reads a commit's workflow runs, check runs and statuses in full through the `lib/gh.sh` seam and prints one JSON line per check with its bucket; it prints nothing unless every page was read, and passes a rate-limit cool-down's exit 75 through.
