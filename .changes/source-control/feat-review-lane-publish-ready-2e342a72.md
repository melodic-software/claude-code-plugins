---
bump: minor
---

### Added

- The worktree review lane (`scripts/worktree-review-lane.sh`) publishes in the mode a repository's new `worktree_review_publish_mode` key in `docs/conventions/source-control.yaml` names, read from the default branch. `held`, the default, keeps the draft labeled `do-not-merge`. `ready`, after the push, files one issue describing the recovered change (titled "Land recovered work from branch <branch>", in the Task form's Context, Proposed work and Acceptance criteria sections), then opens a ready pull request whose body's first line is `Closes #<issue>` and carries Summary, Fix, Verification and Related sections, so the repository's own review and merge lanes finish it; a failed issue keeps the worktree as `issue-failed`, with no pull request, and counts toward the publish cap. An unknown value uses `held` and logs a line. In both modes the lane now checks with `git merge-tree --write-tree` that the branch still merges cleanly into the base before anything is pushed: a conflict records the verdict as `release` (the reap's recovery ref keeps the commits), naming the conflict, and a merge-tree failure keeps the worktree as `merge-check-failed`.
