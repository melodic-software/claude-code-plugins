---
bump: patch
---

### Fixed

- `/work-items:work-loop` and `/work-items:attend-queue` now receive the `lane_instance` and `lane_app_slug` values you set, and `/work-items:triage` receives `lane_app_slug`. Before, the skills used the defaults and did not say so.
