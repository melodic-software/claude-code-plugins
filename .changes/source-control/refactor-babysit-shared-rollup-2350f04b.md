---
bump: patch
---

### Changed

- babysit-prs classifies status checks with the shared rule, `lib/check-rollup.jq`, run through `jq`: of overlapping runs of one check the last started now stands (not the last completed), and two apps posting one check name stay two checks. Without `jq` on PATH, or when the rule fails, the PR is held with an error naming `jq` rather than read as pending.

### Fixed

- babysit-prs's REST check rollup reads every page of the commit's workflow runs, so a check run whose workflow run falls past the first 100 keeps its workflow name and event.
