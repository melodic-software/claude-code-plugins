---
bump: patch
---

### Changed

- quality-gate's code mode and its native-overlap record now route by what `/code-review` still lacks, not by `REVIEW.md`: Claude Code 2.1.333 and 2.1.334 let the bundled `/code-review` follow a `REVIEW.md` committed in the reviewed repository, so the mode is chosen when a review must apply the organization's `REVIEW.md`, subscribed standards layers or the loosened-check criterion. The record's evidence and recheck trigger are updated, and its keep verdict is re-confirmed (#20281, #20413).
