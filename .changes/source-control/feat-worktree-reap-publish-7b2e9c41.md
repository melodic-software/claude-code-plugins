---
bump: minor
---

### Added

- The worktree review lane (`scripts/worktree-review-lane.sh`) acts on a `publish` verdict: it pushes the worktree's unlanded commits through `scripts/lane-push.sh` and opens a draft PR labeled `do-not-merge` with `gh pr create`, titled by the first unlanded commit and recorded with its URL. It publishes only when origin's GitHub owner is listed in the new `worktree_review_publish_owners` option (empty by default, so publishing is off and the worktree is kept as `publish-disabled`), after `gitleaks git` with the plugin's pinned config (worktree allowlists, ignore files and `gitleaks:allow` comments disregarded) and a home-directory path check over the commits find nothing, and while fewer than `worktree_review_publish_cap` (default 2) PRs opened in the last 20 hours; past the cap the worktree stays unjudged for the next run. A scan hit, a missing scanner, a foreign owner, or a failed push or PR keeps the worktree with that reason. A `publish` answer for a branch with no commit in 30 days is recorded as `release`.
