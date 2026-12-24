---
bump: patch
---

### Fixed

- `map-corpus` discovery refuses a sitemap that declares a DTD in every encoding. A UTF-16 sitemap could pass the check, and its entities were expanded.

### Changed

- The re-layout contract of `video-digest` and the frame classification rules of `course-digest` are now in the skill documents, no longer in script comments.
- Scripts carry fewer comments and fewer lint suppressions.
