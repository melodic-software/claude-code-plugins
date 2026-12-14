---
bump: patch
---

### Fixed

- `/work-items:work-loop` and `/work-items:attend-queue` now receive the `lane_instance` and `lane_app_slug` values you set, and `/work-items:triage` receives `lane_app_slug`. Before, the values you set were ignored. If you had set `lane_instance`, the lane now starts a new status comment under that id and leaves the old one, with its saved loop state, in place.
