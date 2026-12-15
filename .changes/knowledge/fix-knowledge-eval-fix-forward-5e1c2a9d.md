---
bump: patch
---

### Fixed

- **`video-digest`: materializing the queue runs as separate commands.** The `claims/` directory is made by one `mkdir -p` call, and a missing `QUEUE.md` is written from the template with Read and Write, so a permission check that refuses chained commands no longer blocks the queue and an existing queue is never overwritten.
- **`course-digest`: a slug-only `analyze`, `resume` or `continue` finds its course directory with a Glob** of `courses/*/<slug>/course.json` instead of a shell `cd` or `find`.
