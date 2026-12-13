---
bump: patch
---

### Changed

- `babysit-prs` worker briefs and `babysit-loop` resolution dispatches no longer carry the discipline sweep preamble or its inline fallback. The loop-lane contract dropped that preamble: lane output rests on `CI Status` and the merge gate.
