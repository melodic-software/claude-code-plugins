---
bump: patch
---

### Fixed

- `/playwright:playwright` resolves one artifact directory before the first capture, the memory slice `<memory_dir>/<topic-slug>/playwright/` inside a repository or a per-run directory under the OS temp directory outside one, and passes every snapshot, screenshot, PDF, trace and video a path inside it, so captures no longer land in the working directory.
