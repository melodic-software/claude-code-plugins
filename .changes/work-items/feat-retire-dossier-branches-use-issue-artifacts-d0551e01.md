---
bump: major
---

### Removed

- **Breaking:** Retired the `/work-items:track dossier-branches` action and `reference/dossier-branch-step.md`, removing dossier-branch cleanup from `/work-items:decompose`, `/work-items:ship`, and `/work-items:work` in favor of native issue artifacts. Remove any leftover remote `dossier/*` branches manually.

### Added

- Added `/work-items:track artifact` (`put`, `list`, `get`) wrapping the tracker seam's `put-artifact`, `list-artifacts`, and `get-artifact` verbs.
