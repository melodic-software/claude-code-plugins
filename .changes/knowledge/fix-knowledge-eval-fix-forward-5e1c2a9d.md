---
bump: patch
---

### Fixed

- **`video-digest`: materializing the queue runs as separate commands.** The `claims/` directory is made by one `mkdir -p` call and `QUEUE.md` is copied from the template by a separate call, or written from it, so a permission check that refuses chained commands no longer blocks the queue.
- **`course-digest`: a slug-only `analyze`, `resume` or `continue` finds its course directory with a Glob** of `courses/*/<slug>/course.json` instead of a shell `cd` or `find`.
