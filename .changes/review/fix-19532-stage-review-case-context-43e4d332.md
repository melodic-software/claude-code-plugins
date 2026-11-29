---
bump: none
---

Eval-only change: the revert cases now carry what the code-review lane reads beside the diff. `revert-cases.sh build` stages the base-side review criteria (`REVIEW.md`, the `CLAUDE.md` and `AGENTS.md` above each changed file, its directory `README.md`, and the `.claude/rules` files whose `paths:` match) and writes each closing issue into the pull request context as it stood at the merge, in the lane's `## Closing issue` form, recording the revision in `issue-revisions.tsv`. A new `refresh` command rewrites an existing case's fixtures, and every revert case's fixtures are regenerated with it. The 6500 case gains two borderline must-fail samples from real replies.
