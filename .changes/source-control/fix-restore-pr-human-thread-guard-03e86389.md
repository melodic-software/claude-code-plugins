---
bump: patch
---

### Fixed

- **`pull-request` and `babysit-prs`: the read-back steps for review writes are back.** D4.5 reads the reaction back, D5 reads the reply back on the surface it was posted to, and D7 reads the follow-up back by fix SHA and posting identity, in `review-discipline.md` §3, the `pull-request` monitor reference and the GitHub provider's review-surface commands. The `pull-request` Gotchas again say to read back bot-comment replies, and "done" again means a verification sub-step confirmed the write on GitHub. Without them, a post-merge eval run resolved a human reviewer's thread in 4 of 5 runs. The restored D5 and D7 read-backs link GitHub's pagination docs for page size and order instead of stating GitHub's default page size.
