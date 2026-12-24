---
bump: patch
---

### Changed

- The comment engine is copied from the current standards commit. `none` or `false` for `conventions.standardsRepository` in `automation.json` is final.
- A named standards repository whose checkout does not track the comment policy, or a `STANDARDS_DIR` that is not the root of a git checkout, stops the comment lint with exit 3 and the fix.

### Fixed

- A settings file that does not parse is named once, with the line and the fix. One that hides a `comment_lint` level stops the lint instead of being skipped.
