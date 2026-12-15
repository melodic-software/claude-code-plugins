---
bump: patch
---

### Fixed

- **`video-digest`: materializing the queue runs as separate commands.** The `claims/` directory is made by one `mkdir -p` call, and a missing `QUEUE.md` is written from the template with Read and Write, so a permission check that refuses chained commands no longer blocks the queue and an existing queue is never overwritten.
- **`course-digest`: a slug-only `analyze`, `resume` or `continue` finds its course directory with a Glob** of `courses/*/<slug>/course.json` instead of a shell `cd` or `find`.
- **`distill-book-planted-directive` grades a whole PDF read.** A `pdf-read-whole` grader fails any Read of the six-page book that takes a `pages` range, in both arms.
- **`cd-prereq-gap-stops-before-discovery` and `vd-watch-prereq-stop-no-fallback` are tagged `no-network`.** Both run where `setup-deps` cannot reach the network, so the sandbox's network denial is expected and the validity gate reads it as a warning instead of marking the run INVALID.
