---
bump: none
---

Eval-only change: the revert cases now carry what the code-review lane reads beside the diff. `revert-cases.sh build` stages the base-side review criteria (`REVIEW.md`, the `CLAUDE.md` and `AGENTS.md` above each changed file, its directory `README.md`, and the `.claude/rules` files whose `paths:` match) and writes each closing issue into the pull request context as it stood at the merge, in the lane's `## Closing issue` form, recording the revision in `issue-revisions.tsv`. A new `refresh` command rewrites an existing case's fixtures, and eleven cases are refreshed with it. Three cases whose defect no rule named at PR time (12114, 12162, 12186) are replaced by revert cases whose cause a reviewer could see then: 18692 (an import cycle under a top-level await), 14667 (per-issue status reads multiplying each sweep's calls) and 15119 (newly visible issues growing each sweep's work). The 6500 case gains two borderline must-fail samples from real replies.
