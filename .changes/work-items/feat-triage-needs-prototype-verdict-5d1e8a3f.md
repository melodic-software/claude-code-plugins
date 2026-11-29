---
bump: minor
---

### Added

- `/work-items:triage --ci` can return `needs_prototype`: `true` when the done-when turns on a look-or-behave question a throwaway prototype on synthetic data would answer before the spec is exact. The intake lane then sets the issue's Work status to `needs-prototype` in place of `ready`; a flag still holds the issue for a person first.
