---
bump: patch
---

### Fixed

- The judge-calibration opus rater passes its allow rules as one comma-separated `--allowedTools` value, `Read(//<case repo>/**),Grep(...),Glob(...)`. Claude Code 2.1.333 stops the launch on some lists given as several values, and the old single-slash rules anchored at the working directory, so they matched nothing (#20291).
