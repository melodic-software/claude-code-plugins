---
bump: patch
---

### Fixed

- `/work-items:work-loop` and `/work-items:attend-queue` now receive the `lane_instance` and `lane_app_slug` values you set, and `/work-items:triage` receives `lane_app_slug`. Before, the values you set were ignored. If you had set `lane_instance`, `/work-items:attend-queue` now starts a new status comment under that id and leaves the old one in place. `/work-items:work-loop` keeps the id in its saved state when it has one; pass `--instance` to switch.
