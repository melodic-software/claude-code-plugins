---
bump: patch
---

### Changed

- Every immediate merge in `pull-request` and `babysit-prs` now runs as one command that confirms the required checks first: `gh pr checks <N> -R <owner>/<repo> --required && gh pr merge <N> -R <owner>/<repo> <flags>`, and the same prefix goes before an async merge API direct merge and a `babysit-prs` merge-gate `--merge` run. An `--auto` arm and a merge-queue enqueue keep their unprefixed form, since they are placed before checks finish. The GitHub merge command reference holds the full form and what a pending check or a base with no required checks means for the merge; the other references point at it.
