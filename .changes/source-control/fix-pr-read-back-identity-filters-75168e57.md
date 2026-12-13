---
bump: patch
---

### Fixed

- **`pull-request` and `babysit-prs`: the D4.5 and D7 read-backs match the write just made.** The D4.5 reaction read-back filters on the reaction's content as well as your login, so an earlier pass's reaction with other content no longer confirms a failed write. The D7 follow-up read-backs match the comment id the write returned, as D5's do. The D4.5 endpoint rule and the review-body exemption sit on the D4.5 write step again. The changes are in `review-discipline.md` §3, the `pull-request` monitor reference and the GitHub provider's review-surface commands.
