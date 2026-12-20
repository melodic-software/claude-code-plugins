---
bump: patch
---

### Fixed

- **`course-digest`: slide text is read from the curated frames.** The multimodal evaluation says Phase 3 visual review reads slides, instead of listing slide text as not extracted.
- **`video-digest`: the synthesis-count floors are warn-only.** The quality gates keep "nearly met is not met" for blocking criteria and say `synthesis-count-floor` and `synthesis-per-hour` only warn, matching the outcome checker, instead of calling a frame count just under the floor a failure.
