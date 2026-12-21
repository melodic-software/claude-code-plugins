---
bump: patch
---

### Changed

- Replace `imghash` in `vendor/video-digestion/frames/dedup.js` with an
  `ffmpeg` 9x8 grayscale dHash and prune `imghash` from extraction lockfiles.
