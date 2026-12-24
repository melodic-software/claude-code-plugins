---
bump: patch
---

### Changed

- `/disk-hygiene:clean`: a directory whose contents could not be read is no longer listed as empty, a failed Git or open-file probe blocks only its own candidate in a preview, a hint that one policy file both adds and disables stays off, and the deep inventory stops at a mount point whose name is not UTF-8.
