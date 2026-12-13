---
bump: patch
---

### Fixed

- `/knowledge:course-digest`'s multimodal evaluation says the Phase 3 visual agent reads slides from the curated frames, instead of listing slide text as not extracted.
- `/knowledge:video-digest`'s quality gates keep "nearly met is not met" for blocking criteria and say the two synthesis-count floors are warn-only, matching the outcome checker, instead of calling a frame count just under the floor a failure.
