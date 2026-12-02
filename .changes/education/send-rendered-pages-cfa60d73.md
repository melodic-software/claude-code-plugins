---
bump: patch
---

### Changed

- `/education:teach`, `/education:illustrate` and `/education:quiz-me` now also send the page they write (a lesson, primer, explainer page or quiz report) with the built-in `SendUserFile` tool when it resolves in the session, so a reader on Remote Control or in a cloud session gets the page instead of only its path. Each skill gains a Boundary section for the tool.
