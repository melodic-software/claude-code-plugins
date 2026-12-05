---
bump: patch
---

### Fixed

- `course-digest` no longer crashes the `--phase contact-sheets` run on a lesson with more than 16 frames. The shared contact-sheet step now writes one sheet per 4x4 grid (`<name>-0.jpg`, `<name>-1.jpg`, ...) and reports every sheet it wrote, and a rerun skips a lesson once all of its sheets exist.
