---
bump: patch
---

### Fixed

- **`pull-request` and `babysit-prs`: the read-back steps for review writes are back.** D4.5 reads the reaction back, D5 reads the reply back on the surface it was posted to, and D7 reads the follow-up back by fix SHA and posting identity, in `review-discipline.md` §3, the `pull-request` monitor reference and the GitHub provider's review-surface commands. The `pull-request` Gotchas again say to read back bot-comment replies, and "done" again means a verification sub-step confirmed the write on GitHub. Without them, a post-merge eval run resolved a human reviewer's thread in 4 of 5 runs. The restored D5 and D7 read-backs link GitHub's pagination docs for page size and order instead of stating GitHub's default page size. The restored read-backs also match on posting identity: the D5 conversation read-back needs your login and the D5 marker, and the D7 inline read-back needs the fix SHA and your login, since the D5 reply alone matched the old filter. Both D5 read-backs also match the comment id the write returned, so an earlier D5 reply by the same account no longer passes a failed write, and the GitHub provider's commands now match `review-discipline.md` §3, with an inline D7 row added.
