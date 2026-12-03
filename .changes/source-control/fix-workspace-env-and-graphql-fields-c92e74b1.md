---
bump: patch
---

### Fixed

- Guard `git show '<sha>:docs/conventions/workspace-environment.md'` with `git ls-tree --name-only` in `/source-control:worktree` so repositories without that optional file do not hit exit-128 errors.
- Clarify in the GitHub provider reference that `isInMergeQueue`, `mergeQueueEntry`, and `reviewThreads` are GraphQL-only (`gh api graphql`) and are not valid `gh pr view --json` fields.
