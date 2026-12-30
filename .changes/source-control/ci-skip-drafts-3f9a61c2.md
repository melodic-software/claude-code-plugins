---
bump: patch
---

### Removed

- The merge gate and `babysit-prs` no longer ignore a pr-verify FAIL that was judged on a draft. Drafts start no checks any more, so no such FAIL arises, and every FAIL at the head now counts.
