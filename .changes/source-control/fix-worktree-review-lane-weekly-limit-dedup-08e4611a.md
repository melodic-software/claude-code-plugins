---
bump: patch
---

### Fixed

- The worktree review lane treats a judge's "hit your weekly limit" (or session, daily, monthly) message as a usage limit, so the nightly reap exits 0 instead of failing with a toast.
- The worktree review lane releases a worktree whose commit already has an open or merged pull request in its repository, found from another worktree's publish verdict or GitHub's list of the commit's pull requests, instead of opening a second pull request for the same commit; a pull request closed unmerged does not count.
- The worktree reap and the review lane read the first or first 100 held files without a `printf | head` pipe, which logged hundreds of `printf: Broken pipe` lines per run.
