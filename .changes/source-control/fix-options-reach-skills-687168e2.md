---
bump: patch
---

### Fixed

- `/source-control:babysit-loop` now receives the `lane_instance` and `lane_app_slug` values you set, and `/source-control:setup` receives your three `setup_inference_*` values. Before, the values you set were ignored. If you had set `lane_instance`, the lane now starts a new status comment under that id and leaves the old one, with its saved loop state, in place.
