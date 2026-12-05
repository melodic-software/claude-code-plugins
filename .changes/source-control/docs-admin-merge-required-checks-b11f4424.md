---
bump: patch
---

### Changed

- Every immediate merge in `pull-request` and `babysit-prs` now runs as one command that confirms the required checks first: `gh pr checks <N> -R <owner>/<repo> --required && gh pr merge <N> -R <owner>/<repo> <flags>`, and the same prefix goes before an async merge API direct merge and a `babysit-prs` merge-gate `--merge` run. An `--auto` arm and a merge-queue enqueue keep their unprefixed form, since they are placed before checks finish. A base with no required checks (gh's `no required checks reported`) merges without the prefix, and a session where GraphQL is refused merges through the async merge API without it; both still follow a `READY` merge-readiness verdict. The GitHub merge command reference holds the full form; the other references point at it.
