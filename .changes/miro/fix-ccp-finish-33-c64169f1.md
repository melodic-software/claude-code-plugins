---
bump: patch
---

### Changed

- A Miro API token pasted with spaces or a newline around it works, and `miro_detect_overlaps` compares notes only inside the same frame, so notes in different frames are no longer reported as overlapping.
