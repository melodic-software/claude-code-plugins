---
bump: patch
---

### Changed

- Replace `node-pptx-parser` with `jszip` (`ppt/slides/slide*.xml` count) and
  `linkinator` with Node 24 native `fetch()` + `AbortSignal.timeout(8000)` in
  `skills/generate/output/build/validate.js`.
