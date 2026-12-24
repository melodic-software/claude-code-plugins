---
bump: patch
---


### Fixed

- The `course-digest` workflow runs `discover-resources.js` through `run.mjs`, which refuses a course directory in a public repository, and says which command saves the login it needs.

### Changed

- The shared extraction libraries carry fewer comments, and their `frames/models` and `shared/media-artifacts` exports, which held only comments, are gone.
